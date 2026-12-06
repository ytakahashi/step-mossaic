import Foundation
import StepMossaicDomain
import SwiftData

/// SwiftData-backed cache of daily step totals and the HealthKit sync anchor.
///
/// Main-actor isolated: the store wraps a single `ModelContext`, which is not
/// `Sendable`. The daily cache is tiny (a decade is ~3,650 rows), so a single
/// context driven from the main actor is sufficient and avoids cross-actor
/// `ModelContext` hazards. The `StepLogStore` conformance is therefore an
/// isolated conformance; all callers run on the main actor.
@MainActor
final class SwiftDataStepLogStore {
  /// Singleton key for the one HealthKit step anchor row.
  private static let anchorID = "healthkit.steps"

  private let context: ModelContext
  /// Used to re-normalize stored instants back into `Day` values on read.
  private let calendar: Calendar
  /// Source of the persistence-only `updatedAt` stamp; injected so tests stay
  /// deterministic instead of reading the wall clock.
  private let now: @MainActor () -> Date

  init(
    context: ModelContext,
    calendar: Calendar = .current,
    now: @escaping @MainActor () -> Date = { Date() }
  ) {
    self.context = context
    self.calendar = calendar
    self.now = now
  }

  private func anchorRecord() throws -> SyncAnchorRecord? {
    let id = Self.anchorID
    let descriptor = FetchDescriptor<SyncAnchorRecord>(
      predicate: #Predicate { $0.id == id }
    )
    return try context.fetch(descriptor).first
  }

  private func logRecords(in interval: DayInterval) -> FetchDescriptor<DailyStepLogRecord> {
    // Match Day(containing:) for both bounds, including records whose stored
    // midnight falls at a different local time after a time zone change.
    let start = interval.start.start
    let end = interval.end.adding(days: 1, calendar: calendar).start
    return FetchDescriptor(
      predicate: #Predicate { $0.date >= start && $0.date < end },
      sortBy: [SortDescriptor(\.date, order: .forward)]
    )
  }
}

extension SwiftDataStepLogStore: @MainActor StepLogStore {
  /// Inserts or updates each day's total, keyed by the day's start instant.
  ///
  /// An existing row for the same day is updated in place so the unique-date
  /// identity is preserved; a new day is inserted. Every touched row is stamped
  /// with the current time so re-sync can resolve last-writer-wins.
  func upsert(_ days: [DailySteps]) throws {
    let timestamp = now()
    for daily in days {
      let date = daily.day.start
      let descriptor = FetchDescriptor<DailyStepLogRecord>(
        predicate: #Predicate { $0.date == date }
      )
      if let existing = try context.fetch(descriptor).first {
        existing.apply(daily, updatedAt: timestamp)
      } else {
        context.insert(DailyStepLogRecord(daily, updatedAt: timestamp))
      }
    }
    try context.save()
  }

  /// Replaces the inclusive range, removing cached days omitted by the source.
  func replaceLogs(in interval: DayInterval, with days: [DailySteps]) throws {
    var replacements = Dictionary(
      days.lazy.filter { interval.contains($0.day) }.map { ($0.day.start, $0) },
      uniquingKeysWith: { _, last in last })
    let records = try context.fetch(logRecords(in: interval))
    let timestamp = now()

    // Keep existing date identities so the replacement owns one row per unique key.
    for record in records {
      if let daily = replacements.removeValue(forKey: record.date) {
        record.apply(daily, updatedAt: timestamp)
      } else {
        context.delete(record)
      }
    }
    for daily in replacements.values {
      context.insert(DailyStepLogRecord(daily, updatedAt: timestamp))
    }
    do {
      try context.save()
    } catch {
      context.rollback()
      throw error
    }
  }

  /// Returns one log per cached local day in the inclusive interval, in ascending order.
  /// For duplicate days, the latest `updatedAt` wins, with the later stored date
  /// breaking ties.
  /// Reading leaves the persisted records intact.
  func logs(in interval: DayInterval) throws -> [DailySteps] {
    let recordsByDay = try Dictionary(
      context.fetch(logRecords(in: interval)).map {
        (Day(containing: $0.date, calendar: calendar), $0)
      },
      uniquingKeysWith: { current, candidate in
        // An older record can match the current day's midnight after a time zone change.
        // The unique stored date makes the result independent of fetch order.
        (current.updatedAt, current.date) < (candidate.updatedAt, candidate.date)
          ? candidate : current
      }
    )
    return recordsByDay.values
      .map { $0.toDomain(calendar: calendar) }
      .sorted { $0.day < $1.day }
  }

  /// Returns the earliest stored day, fetching a single row rather than scanning.
  func earliestLoggedDay() throws -> Day? {
    var descriptor = FetchDescriptor<DailyStepLogRecord>(
      sortBy: [SortDescriptor(\.date, order: .forward)]
    )
    descriptor.fetchLimit = 1
    return try context.fetch(descriptor).first?.toDomain(calendar: calendar).day
  }

  func anchorState() throws -> SyncAnchor? {
    try anchorRecord()?.toDomain()
  }

  func saveAnchor(_ anchor: SyncAnchor) throws {
    if let existing = try anchorRecord() {
      existing.apply(anchor)
    } else {
      context.insert(
        SyncAnchorRecord(id: Self.anchorID, lastSyncedDate: anchor.lastSyncedDate)
      )
    }
    try context.save()
  }

  /// Clears the cached daily logs and the sync anchor.
  ///
  /// Frozen marimo are owned by `SwiftDataMarimoStore`; a full cache rebuild
  /// resets each store independently so neither reaches across aggregates.
  func reset() throws {
    try context.delete(model: DailyStepLogRecord.self)
    try context.delete(model: SyncAnchorRecord.self)
    try context.save()
  }
}
