import Foundation
import StepMossaicDomain
import Testing

@testable import StepMossaic

private struct TestError: Error {}

/// Records publisher calls along with whether the step cache still held data.
@MainActor
private final class SpyGlancePublisher: GlancePublishing {
  enum Call: Equatable {
    case publish(hasCachedLogs: Bool)
    case clear(hasCachedLogs: Bool)
  }

  private(set) var calls: [Call] = []
  var errorToThrow: Error?
  private let store: FakeStepLogStore

  init(store: FakeStepLogStore) { self.store = store }

  func publish() throws {
    calls.append(.publish(hasCachedLogs: !store.storage.isEmpty))
    if let errorToThrow { throw errorToThrow }
  }

  func clear() throws {
    calls.append(.clear(hasCachedLogs: !store.storage.isEmpty))
    if let errorToThrow { throw errorToThrow }
  }
}

@MainActor
private struct Fixture {
  let source = FakeStepSource(
    status: .requested,
    stepsToReturn: [DailySteps(day: makeDay(2026, 6, 27), steps: 8_432)],
    earliest: makeDate(2026, 6, 27))
  let store = FakeStepLogStore()
  let marimoStore = FakeMarimoStore()
  let publisher: SpyGlancePublisher

  init() { publisher = SpyGlancePublisher(store: store) }

  func makeModel(reporter: @escaping DiagnosticsReporter = { _, _ in }) -> StepSyncModel {
    let coordinator = StepSyncCoordinator(
      source: source, stepLogStore: store, marimoStore: marimoStore, calendar: testCalendar,
      now: { makeDate(2026, 6, 28) })
    return StepSyncModel(
      coordinator: coordinator, glancePublisher: publisher, reporter: reporter)
  }
}

@MainActor
@Test("A fully settled sync publishes once")
func settledSyncPublishes() async {
  // Arrange
  let fixture = Fixture()

  // Act
  await fixture.makeModel().start()

  // Assert
  #expect(fixture.publisher.calls == [.publish(hasCachedLogs: true)])
}

@MainActor
@Test("A sync that settles on empty still publishes, so stale data can be removed")
func emptySyncPublishes() async {
  // Arrange
  let fixture = Fixture()
  fixture.source.earliest = nil

  // Act
  await fixture.makeModel().start()

  // Assert
  #expect(fixture.publisher.calls == [.publish(hasCachedLogs: false)])
}

@MainActor
@Test(
  "A failure at any step of a sync publishes nothing",
  arguments: [DiagnosticOperation.sync, .refreshFrozenMarimos, .coverage])
func failedSyncDoesNotPublish(failingStep: DiagnosticOperation) async {
  // Arrange
  let fixture = Fixture()
  var failures: [DiagnosticOperation] = []
  let model = fixture.makeModel { operation, outcome in
    if case .failure = outcome { failures.append(operation) }
    // The marimo refresh reads coverage too, so fail that read only once it is done.
    if failingStep == .coverage, operation == .refreshFrozenMarimos {
      fixture.store.earliestLoggedDayErrorToThrow = TestError()
    }
  }
  if failingStep == .sync { fixture.source.errorToThrow = TestError() }
  if failingStep == .refreshFrozenMarimos {
    // A completed past month makes the refresh reach the marimo store.
    fixture.source.stepsToReturn.append(DailySteps(day: makeDay(2026, 5, 10), steps: 5_000))
    fixture.marimoStore.errorToThrow = TestError()
  }

  // Act
  await model.start()

  // Assert
  #expect(failures == [failingStep])
  #expect(fixture.publisher.calls.isEmpty)
}

@MainActor
@Test("A rebuild clears published data before wiping the cache, then publishes again")
func rebuildClearsThenPublishes() async {
  // Arrange
  let fixture = Fixture()
  let model = fixture.makeModel()
  await model.start()

  // Act
  await model.rebuild()

  // Assert: the cache still holding logs at `clear` proves it ran before the wipe.
  #expect(
    fixture.publisher.calls == [
      .publish(hasCachedLogs: true), .clear(hasCachedLogs: true), .publish(hasCachedLogs: true),
    ])
}

@MainActor
@Test("A publisher failure is reported for diagnostics without failing the sync")
func publisherFailureKeepsPhase() async {
  // Arrange
  let fixture = Fixture()
  var failures: [(DiagnosticOperation, DiagnosticOutcome)] = []
  let model = fixture.makeModel { operation, outcome in
    if case .failure = outcome { failures.append((operation, outcome)) }
  }

  // Act
  fixture.publisher.errorToThrow = GlancePublishingError.marimoRenderingFailed
  await model.start()
  fixture.publisher.errorToThrow = TestError()
  await model.rebuild()

  // Assert
  #expect(model.phase == .ready)
  #expect(model.failureKind == nil)
  #expect(failures.map(\.0) == [.glancePublish, .glanceClear, .glancePublish])
  #expect(
    failures.map(\.1) == [.failure(.rendering), .failure(.persistence), .failure(.persistence)])
}
