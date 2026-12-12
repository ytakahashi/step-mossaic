import Foundation
import Testing

@testable import StepMossaicDomain

private func makeCalendar(
  firstWeekday: Int, timeZone: String = "UTC"
) -> Calendar {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: timeZone)!
  calendar.firstWeekday = firstWeekday
  return calendar
}

/// Builds a snapshot at noon on `today`, covered since `firstAvailableDay`.
private func makeSnapshot(
  today: Day,
  stepsByDay: [Day: Int] = [:],
  firstAvailableDay: Day?,
  lastSyncedDay: Day? = nil,
  calendar: Calendar
) -> GlanceSnapshot? {
  GlanceSnapshotBuilder.snapshot(
    at: calendar.date(byAdding: .hour, value: 12, to: today.start)!,
    stepsByDay: stepsByDay,
    marimo: nil,
    coverage: StepDataCoverage(
      firstAvailableDay: firstAvailableDay, lastSyncedDay: lastSyncedDay ?? today),
    calendar: calendar,
    levelScale: StepLevelScale()
  )
}

struct RecentDaysCase: Sendable {
  let name: String
  let firstWeekday: Int
  let timeZone: String
  let today: [Int]
  let expectedStart: [Int]
  let expectedCount: Int
}

@Test(
  "Recent days run from the start of the fifth calendar week back through today",
  arguments: [
    // The current week counts as one of the five even when it holds a single day.
    RecentDaysCase(
      name: "first day of a week", firstWeekday: 1, timeZone: "UTC",
      today: [2026, 6, 28], expectedStart: [2026, 5, 31], expectedCount: 29),
    RecentDaysCase(
      name: "last day of a week", firstWeekday: 1, timeZone: "UTC",
      today: [2026, 6, 27], expectedStart: [2026, 5, 24], expectedCount: 35),
    // The same Sunday closes the week when weeks start on Monday.
    RecentDaysCase(
      name: "Monday-first calendar", firstWeekday: 2, timeZone: "UTC",
      today: [2026, 6, 28], expectedStart: [2026, 5, 25], expectedCount: 35),
    RecentDaysCase(
      name: "across a year boundary", firstWeekday: 1, timeZone: "UTC",
      today: [2026, 1, 7], expectedStart: [2025, 12, 7], expectedCount: 32),
    // DST starts on March 8 and ends on November 1, 2026: 23- and 25-hour days
    // must neither skip nor repeat a day.
    RecentDaysCase(
      name: "across the start of DST", firstWeekday: 1, timeZone: "America/New_York",
      today: [2026, 3, 11], expectedStart: [2026, 2, 8], expectedCount: 32),
    RecentDaysCase(
      name: "across the end of DST", firstWeekday: 1, timeZone: "America/New_York",
      today: [2026, 11, 4], expectedStart: [2026, 10, 4], expectedCount: 32),
  ])
func recentDaysAlignToCalendarWeeks(testCase: RecentDaysCase) throws {
  // Arrange
  let calendar = makeCalendar(firstWeekday: testCase.firstWeekday, timeZone: testCase.timeZone)
  func day(_ parts: [Int]) -> Day { makeDay(parts[0], parts[1], parts[2], calendar: calendar) }
  let today = day(testCase.today)

  // Act
  let snapshot = try #require(
    makeSnapshot(
      today: today, firstAvailableDay: makeDay(2025, 1, 1, calendar: calendar), calendar: calendar))

  // Assert
  let expected = DayInterval(start: day(testCase.expectedStart), end: today)
  #expect(snapshot.recentDays.map(\.day) == expected.days(calendar: calendar))
  #expect(snapshot.recentDays.count == testCase.expectedCount)
}

@Test("Recent levels are ranked over three months, not just the recent weeks")
func recentLevelsMatchThreeMonthHeatmap() throws {
  // Arrange: the busiest days fall before the recent weeks, so ranking only the
  // recent weeks would lift the recent days to a higher level.
  let calendar = makeCalendar(firstWeekday: 1)
  let today = makeDay(2026, 6, 27)
  let stepsByDay = [
    makeDay(2026, 4, 10): 20_000,
    makeDay(2026, 4, 11): 18_000,
    makeDay(2026, 4, 12): 16_000,
    makeDay(2026, 6, 20): 3_000,
    makeDay(2026, 6, 25): 6_000,
  ]
  let firstDay = makeDay(2026, 4, 1)
  let coverage = StepDataCoverage(firstAvailableDay: firstDay, lastSyncedDay: today)
  func levels(over interval: DayInterval) -> [Day: StepLevel] {
    let heatmap = StepHeatmapGenerator.heatmap(
      for: interval, stepsByDay: stepsByDay, coverage: coverage, calendar: calendar,
      levelScale: StepLevelScale())
    return heatmap.cells.reduce(into: [:]) { result, cell in
      if case .available(_, let level) = cell.state { result[cell.day] = level }
    }
  }

  // Act
  let snapshot = try #require(
    makeSnapshot(
      today: today, stepsByDay: stepsByDay, firstAvailableDay: firstDay, calendar: calendar))

  // Assert
  let expected = levels(
    over: HeatmapRange.threeMonths.interval(endingAt: today, calendar: calendar))
  #expect(snapshot.recentDays.allSatisfy { $0.level == expected[$0.day] })
  // Guards the fixture: the two populations must actually disagree.
  let recentOnly = levels(over: DayInterval(start: snapshot.recentDays[0].day, end: today))
  #expect(recentOnly[makeDay(2026, 6, 25)] != expected[makeDay(2026, 6, 25)])
}

@Test("Recent days keep no data apart from an available 0-step day")
func recentDaysSeparateNoDataFromZeroSteps() throws {
  // Arrange
  let calendar = makeCalendar(firstWeekday: 1)
  let firstDay = makeDay(2026, 6, 20)

  // Act
  let snapshot = try #require(
    makeSnapshot(
      today: makeDay(2026, 6, 27), stepsByDay: [firstDay: 5_000], firstAvailableDay: firstDay,
      calendar: calendar))

  // Assert
  let levels = Dictionary(uniqueKeysWithValues: snapshot.recentDays.map { ($0.day, $0.level) })
  #expect(levels[makeDay(2026, 6, 19)] == .some(nil))
  #expect(levels[makeDay(2026, 6, 21)] == .some(.empty))
}

@Test("Today's steps are zero without samples and nil outside coverage")
func todayStepsFollowCoverage() throws {
  // Arrange
  let calendar = makeCalendar(firstWeekday: 1)
  let today = makeDay(2026, 6, 27)
  let firstDay = makeDay(2026, 6, 1)

  // Act
  let covered = try #require(
    makeSnapshot(today: today, firstAvailableDay: firstDay, calendar: calendar))
  let stale = try #require(
    makeSnapshot(
      today: today, firstAvailableDay: firstDay, lastSyncedDay: makeDay(2026, 6, 26),
      calendar: calendar))

  // Assert
  #expect(covered.todaySteps == 0)
  #expect(stale.todaySteps == nil)
}

@Test("No snapshot is built when no step data has ever existed")
func snapshotNilWithoutCoverage() {
  // Act & Assert
  #expect(
    makeSnapshot(
      today: makeDay(2026, 6, 27), firstAvailableDay: nil,
      calendar: makeCalendar(firstWeekday: 1)) == nil)
}
