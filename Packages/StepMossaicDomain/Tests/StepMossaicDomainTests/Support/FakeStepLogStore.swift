import Foundation

@testable import StepMossaicDomain

/// In-memory `StepLogStore` for sync-coordinator tests.
///
/// Plain (non-`Sendable`) like the real store: it is only ever driven from the
/// main actor through the coordinator, so no synchronization is needed.
final class FakeStepLogStore: StepLogStore {
  private(set) var storage: [Day: DailySteps] = [:]
  private var anchor: SyncAnchor?
  /// Number of `upsert` calls, so tests can tell one chunked backfill apart from
  /// a single differential fetch.
  private(set) var upsertCallCount = 0
  /// When set, every call throws this instead of returning, so tests can force
  /// a `StepSyncCoordinator.Failure.persistence` classification.
  var errorToThrow: Error?

  init(seedLogs: [DailySteps] = [], anchor: SyncAnchor? = nil) {
    for log in seedLogs { storage[log.day] = log }
    self.anchor = anchor
  }

  func upsert(_ days: [DailySteps]) throws {
    if let errorToThrow { throw errorToThrow }
    upsertCallCount += 1
    for daily in days { storage[daily.day] = daily }
  }

  func replaceLogs(in interval: DayInterval, with days: [DailySteps]) throws {
    if let errorToThrow { throw errorToThrow }
    storage = storage.filter { !interval.contains($0.key) }
    for daily in days where interval.contains(daily.day) {
      storage[daily.day] = daily
    }
  }

  func logs(in interval: DayInterval) throws -> [DailySteps] {
    if let errorToThrow { throw errorToThrow }
    return storage.values
      .filter { interval.contains($0.day) }
      .sorted { $0.day < $1.day }
  }

  func earliestLoggedDay() throws -> Day? {
    if let errorToThrow { throw errorToThrow }
    return storage.keys.min()
  }

  func anchorState() throws -> SyncAnchor? {
    if let errorToThrow { throw errorToThrow }
    return anchor
  }

  func saveAnchor(_ anchor: SyncAnchor) throws {
    if let errorToThrow { throw errorToThrow }
    self.anchor = anchor
  }

  func reset() throws {
    if let errorToThrow { throw errorToThrow }
    storage.removeAll()
    anchor = nil
  }
}
