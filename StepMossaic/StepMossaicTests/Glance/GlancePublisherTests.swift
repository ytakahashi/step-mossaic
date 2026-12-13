import Foundation
import StepMossaicDomain
import StepMossaicGlance
import Testing

@testable import StepMossaic

private struct TestError: Error {}

/// Drives a publisher over a temporary store with a controllable snapshot and
/// renderer, counting the calls that should be avoided when nothing changed.
@MainActor
private final class Harness {
  var snapshot: GlanceSnapshot?
  var renderError: Error?
  private(set) var renderCount = 0
  private(set) var reloadCount = 0
  let directory: URL
  let store: GlanceStore

  init(snapshot: GlanceSnapshot?) {
    self.snapshot = snapshot
    directory = FileManager.default.temporaryDirectory
      .appending(path: "GlancePublisherTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    store = GlanceStore(directory: directory)
  }

  deinit { try? FileManager.default.removeItem(at: directory) }

  var publisher: GlancePublisher {
    GlancePublisher(
      makeSnapshot: { self.snapshot },
      makeStore: { self.store },
      renderMarimo: { _ in
        self.renderCount += 1
        if let error = self.renderError { throw error }
        return Data("png".utf8)
      },
      reload: { self.reloadCount += 1 },
      calendar: testCalendar
    )
  }

  var storedContent: GlanceContent? {
    guard case .content(let content) = store.load(calendar: testCalendar) else { return nil }
    return content
  }

  var fileNames: [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)))
      ?? []
  }
}

private func makeSnapshot(
  steps: Int = 3_000, sizeUnit: Double = 0.5, updatedAt: Date = makeDate(2026, 12, 12)
) -> GlanceSnapshot {
  let day = makeDay(2026, 12, 12)
  return GlanceSnapshot(
    updatedAt: updatedAt,
    day: day,
    todaySteps: steps,
    month: YearMonth(year: 2026, month: 12),
    marimo: MarimoParameters(
      sizeUnit: sizeUnit, colorLevel: 2, bumpiness: 0.3, seed: 202612, totalSteps: steps),
    recentDays: [GlanceDay(day: day, level: StepLevel(rawValue: 1))],
    levelScale: StepLevelScale()
  )
}

@MainActor
@Test("Publishing stores the content with its marimo image and reloads once")
func publishStoresContent() throws {
  // Arrange
  let harness = Harness(snapshot: makeSnapshot())

  // Act
  try harness.publisher.publish()

  // Assert
  let content = try #require(harness.storedContent)
  #expect(content.todaySteps == 3_000)
  #expect(harness.store.hasMarimoImage(try #require(content.marimoImage)))
  #expect(harness.reloadCount == 1)
}

@MainActor
@Test("A later update time alone causes no write, render, or reload")
func publishSkipsUnchangedContent() throws {
  // Arrange
  let harness = Harness(snapshot: makeSnapshot())
  try harness.publisher.publish()
  let firstUpdate = harness.storedContent?.updatedAt
  harness.snapshot = makeSnapshot(updatedAt: makeDate(2026, 12, 12).addingTimeInterval(3_600))

  // Act
  try harness.publisher.publish()

  // Assert
  #expect(harness.storedContent?.updatedAt == firstUpdate)
  #expect(harness.renderCount == 1)
  #expect(harness.reloadCount == 1)
}

@MainActor
@Test("Changed steps are published without rendering an unchanged marimo again")
func publishReusesMarimoImage() throws {
  // Arrange
  let harness = Harness(snapshot: makeSnapshot(steps: 3_000))
  try harness.publisher.publish()
  harness.snapshot = makeSnapshot(steps: 3_500)

  // Act
  try harness.publisher.publish()

  // Assert
  #expect(harness.storedContent?.todaySteps == 3_500)
  #expect(harness.renderCount == 1)
  #expect(harness.reloadCount == 2)
}

@MainActor
@Test("A lost marimo image is rendered again even when the content is unchanged")
func publishRestoresLostImage() throws {
  // Arrange
  let harness = Harness(snapshot: makeSnapshot())
  try harness.publisher.publish()
  let name = try #require(harness.storedContent?.marimoImage)
  try FileManager.default.removeItem(at: harness.directory.appending(path: name.fileName))

  // Act
  try harness.publisher.publish()

  // Assert
  #expect(harness.store.hasMarimoImage(name))
  #expect(harness.reloadCount == 2)
}

@MainActor
@Test("A failed render still publishes the rest, and the next publish retries it")
func publishWithoutMarimoWhenRenderingFails() throws {
  // Arrange
  let harness = Harness(snapshot: makeSnapshot())
  harness.renderError = TestError()

  // Act
  #expect(throws: GlancePublishingError.marimoRenderingFailed) {
    try harness.publisher.publish()
  }
  let withoutImage = harness.storedContent
  harness.renderError = nil
  try harness.publisher.publish()

  // Assert
  #expect(withoutImage?.todaySteps == 3_000)
  #expect(withoutImage?.marimoImage == nil)
  #expect(harness.storedContent?.marimoImage != nil)
  #expect(harness.reloadCount == 2)
}

@MainActor
@Test("Publishing without any step data removes what was published, once")
func publishClearsWhenDataIsGone() throws {
  // Arrange
  let harness = Harness(snapshot: makeSnapshot())
  try harness.publisher.publish()
  harness.snapshot = nil

  // Act: the second call has nothing left to remove, so it must not reload.
  try harness.publisher.publish()
  try harness.publisher.publish()

  // Assert
  #expect(harness.fileNames.isEmpty)
  #expect(harness.reloadCount == 2)
}

@MainActor
@Test("An unavailable container is reported as an error")
func publishThrowsWithoutContainer() {
  // Arrange
  let publisher = GlancePublisher(
    makeSnapshot: { makeSnapshot() },
    makeStore: { throw GlanceStore.AppGroupError.containerUnavailable },
    renderMarimo: { _ in Data() },
    reload: {},
    calendar: testCalendar
  )

  // Act & Assert
  #expect(throws: GlanceStore.AppGroupError.containerUnavailable) { try publisher.publish() }
  #expect(throws: GlanceStore.AppGroupError.containerUnavailable) { try publisher.clear() }
}
