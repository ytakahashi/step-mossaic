import Foundation
import StepMossaicDomain
import SwiftData
import Testing

@testable import StepMossaic

@MainActor
private func makeStore() throws -> SwiftDataStepLogStore {
  SwiftDataStepLogStore(context: try InMemoryStore.makeContext(), calendar: testCalendar)
}

@MainActor
@Test("Inserts new days and updates an existing day in place")
func stepLogStoreUpsertsByDate() throws {
  // Arrange
  let context = try InMemoryStore.makeContext()
  let store = SwiftDataStepLogStore(context: context, calendar: testCalendar)
  let day = makeDay(2026, 6, 1)
  try store.upsert([DailySteps(day: day, steps: 1000)])

  // Act: a second upsert for the same day must overwrite, not duplicate.
  try store.upsert([DailySteps(day: day, steps: 2500)])

  // Assert
  let logs = try store.logs(in: DayInterval(start: day, end: day))
  #expect(try context.fetchCount(FetchDescriptor<DailyStepLogRecord>()) == 1)
  #expect(logs.first?.steps == 2500)
}

@MainActor
@Test("Returns logs within the interval, inclusive of both bounds, sorted ascending")
func stepLogStoreFetchesInclusiveRangeSorted() throws {
  // Arrange: insert out of order to prove the store sorts.
  let store = try makeStore()
  try store.upsert([
    DailySteps(day: makeDay(2026, 6, 3), steps: 300),
    DailySteps(day: makeDay(2026, 6, 1), steps: 100),
    DailySteps(day: makeDay(2026, 6, 5), steps: 500),
  ])

  // Act: bounds land exactly on stored days, proving both ends are inclusive.
  let logs = try store.logs(
    in: DayInterval(start: makeDay(2026, 6, 1), end: makeDay(2026, 6, 3))
  )

  // Assert
  #expect(logs.map(\.steps) == [100, 300])
}

@MainActor
@Test("Returns the latest synced total per local day in order without modifying the cache")
func stepLogStorePrefersLatestUpdateAfterTimeZoneChange() throws {
  // Arrange
  let context = try InMemoryStore.makeContext()
  let before = DailySteps(day: makeDay(2026, 5, 31), steps: 100)
  let updated = DailySteps(day: makeDay(2026, 6, 1), steps: 250)
  let after = DailySteps(day: makeDay(2026, 6, 2), steps: 300)
  let interval = DayInterval(start: before.day, end: after.day)
  var tokyoCalendar = testCalendar
  tokyoCalendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
  let tokyoDay = Day(containing: after.day.start, calendar: tokyoCalendar)
  let tokyoStore = SwiftDataStepLogStore(
    context: context, calendar: tokyoCalendar, now: { makeDate(2026, 6, 3) })
  let utcStore = SwiftDataStepLogStore(
    context: context, calendar: testCalendar, now: { makeDate(2026, 6, 4) })

  // The Tokyo record has the later stored date, so returning the UTC total proves updatedAt takes precedence.
  try tokyoStore.upsert([DailySteps(day: tokyoDay, steps: 200)])
  try utcStore.upsert([after, updated, before])

  // Act
  let logs = try utcStore.logs(in: interval)

  // Assert
  #expect(logs == [before, updated, after])
  #expect(!context.hasChanges)
  #expect(try context.fetchCount(FetchDescriptor<DailyStepLogRecord>()) == 4)
}

@MainActor
@Test("Prefers the later stored instant when duplicate logs share an update timestamp")
func stepLogStoreBreaksUpdateTimestampTiesByStoredDate() throws {
  // Arrange
  let context = try InMemoryStore.makeContext()
  let store = SwiftDataStepLogStore(context: context, calendar: testCalendar)
  let day = makeDay(2026, 6, 1)
  let interval = DayInterval(start: day, end: day)
  let updatedAt = makeDate(2026, 6, 2)
  let laterMidnight = day.start.addingTimeInterval(15 * 60 * 60)
  context.insert(DailyStepLogRecord(date: laterMidnight, steps: 200, updatedAt: updatedAt))
  context.insert(DailyStepLogRecord(date: day.start, steps: 100, updatedAt: updatedAt))
  try context.save()

  // Act & Assert
  #expect(try store.logs(in: interval) == [DailySteps(day: day, steps: 200)])
}

@MainActor
@Test("Replacing logs includes both bounds and preserves the days outside them")
func stepLogStoreReplacesInclusiveRange() throws {
  // Arrange
  let store = try makeStore()
  let before = DailySteps(day: makeDay(2026, 6, 1), steps: 100)
  let start = DailySteps(day: makeDay(2026, 6, 2), steps: 200)
  let inserted = DailySteps(day: makeDay(2026, 6, 3), steps: 300)
  let end = DailySteps(day: makeDay(2026, 6, 4), steps: 400)
  let after = DailySteps(day: makeDay(2026, 6, 5), steps: 500)
  let updatedEnd = DailySteps(day: end.day, steps: 450)
  try store.upsert([before, start, end, after])

  // Act
  try store.replaceLogs(
    in: DayInterval(start: start.day, end: end.day),
    with: [inserted, updatedEnd, DailySteps(day: after.day, steps: 999)]
  )

  // Assert
  let logs = try store.logs(in: DayInterval(start: before.day, end: after.day))
  #expect(logs == [before, inserted, updatedEnd, after])
}

@MainActor
@Test("Replacing the last day removes a record written in another time zone")
func stepLogStoreReplacesEndDayAfterTimeZoneChange() throws {
  // Arrange
  let context = try InMemoryStore.makeContext()
  let store = SwiftDataStepLogStore(
    context: context, calendar: testCalendar, now: { makeDate(2026, 6, 2) })
  let day = makeDay(2026, 6, 1)
  let interval = DayInterval(start: day, end: day)
  let oldMidnight = day.start.addingTimeInterval(7 * 60 * 60)
  context.insert(DailyStepLogRecord(date: oldMidnight, steps: 200, updatedAt: oldMidnight))
  try context.save()

  // Act
  let replacement = DailySteps(day: day, steps: 300)
  try store.replaceLogs(in: interval, with: [replacement])

  // Assert
  let throughNextDay = DayInterval(start: day, end: makeDay(2026, 6, 2))
  #expect(try store.logs(in: throughNextDay) == [replacement])
  // A deduplicated read would hide the older record if replacement failed to delete it.
  #expect(try context.fetchCount(FetchDescriptor<DailyStepLogRecord>()) == 1)
}

@MainActor
@Test("Anchor round-trips and is absent before any save")
func stepLogStoreAnchorRoundTrips() throws {
  // Arrange
  let store = try makeStore()

  // Act & Assert: no anchor yet.
  #expect(try store.anchorState() == nil)

  // Act: saving twice must keep a single row updated in place.
  try store.saveAnchor(SyncAnchor(lastSyncedDate: makeDate(2026, 6, 1)))
  try store.saveAnchor(SyncAnchor(lastSyncedDate: makeDate(2026, 6, 2)))

  // Assert: the second save overwrote the singleton row.
  let anchor = try store.anchorState()
  #expect(anchor?.lastSyncedDate == makeDate(2026, 6, 2))
}

@MainActor
@Test("Reset clears cached logs and the anchor")
func stepLogStoreResetClearsEverything() throws {
  // Arrange
  let store = try makeStore()
  try store.upsert([DailySteps(day: makeDay(2026, 6, 1), steps: 100)])
  try store.saveAnchor(SyncAnchor(lastSyncedDate: makeDate(2026, 6, 1)))

  // Act
  try store.reset()

  // Assert
  let logs = try store.logs(
    in: DayInterval(start: makeDay(2026, 1, 1), end: makeDay(2026, 12, 31))
  )
  #expect(logs.isEmpty)
  #expect(try store.anchorState() == nil)
}
