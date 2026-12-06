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
  let store = try makeStore()
  let day = makeDay(2026, 6, 1)
  try store.upsert([DailySteps(day: day, steps: 1000)])

  // Act: a second upsert for the same day must overwrite, not duplicate.
  try store.upsert([DailySteps(day: day, steps: 2500)])

  // Assert
  let logs = try store.logs(in: DayInterval(start: day, end: day))
  #expect(logs.count == 1)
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
  let store = SwiftDataStepLogStore(context: context, calendar: testCalendar)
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
