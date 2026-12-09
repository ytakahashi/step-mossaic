import Foundation
import Testing

@testable import StepMossaicDomain

@Test("Monthly total and daily average match the heatmap")
func monthlySummaryMatchesHeatmap() {
  // Arrange
  let calendar = TestCalendar.utc
  let month = YearMonth(year: 2026, month: 6)
  let today = makeDay(2026, 6, 15)
  let coverage = StepDataCoverage(
    firstAvailableDay: makeDay(2026, 6, 8), lastSyncedDay: today)
  let steps = [makeDay(2026, 6, 1): 5_000, makeDay(2026, 6, 8): 800]

  // Act
  let summary = MonthlyStepSummaryCalculator.summary(
    for: month, stepsByDay: steps, previousStepsByDay: [:],
    coverage: coverage, today: today, calendar: calendar)
  let heatmap = StepHeatmapGenerator.heatmap(
    for: month.interval(calendar: calendar), stepsByDay: steps,
    coverage: coverage, calendar: calendar, levelScale: StepLevelScale())

  // Assert
  #expect(summary.totalSteps == heatmap.totalSteps)
  #expect(summary.averageStepsPerAvailableDay == heatmap.averageStepsPerAvailableDay)
}

@Test("Monthly statistics exclude pre-coverage logs and include covered zero-step days")
func monthlySummaryUsesCoveredDays() {
  // Arrange
  let first = makeDay(2026, 6, 8)
  let today = makeDay(2026, 6, 15)
  let coverage = StepDataCoverage(firstAvailableDay: first, lastSyncedDay: today)

  // Act
  let summary = MonthlyStepSummaryCalculator.summary(
    for: YearMonth(year: 2026, month: 6),
    stepsByDay: [makeDay(2026, 6, 1): 5_000, first: 800], previousStepsByDay: [:],
    coverage: coverage, today: today, calendar: TestCalendar.utc)

  // Assert
  #expect(summary.totalSteps == 800)
  #expect(summary.averageStepsPerAvailableDay == 100)
  #expect(summary.bestDay == DailySteps(day: first, steps: 800))
  // The two covered Mondays contribute 800 and 0 steps.
  #expect(summary.weekdayAverages.first { $0.weekday == 2 }?.averageSteps == 400)
  #expect(summary.previousMonthChange == nil)
}

@Test("Compares zero steps only when the selected month has an available day")
func monthlySummaryRequiresCurrentCoverageForComparison() {
  // Arrange
  let previousDay = makeDay(2026, 5, 31)
  let firstDay = makeDay(2026, 6, 1)
  let month = YearMonth(year: 2026, month: 6)
  let coverage = StepDataCoverage(firstAvailableDay: previousDay, lastSyncedDay: firstDay)

  // Act
  let beforeMonth = MonthlyStepSummaryCalculator.summary(
    for: month, stepsByDay: [:], previousStepsByDay: [previousDay: 100],
    coverage: coverage, today: previousDay, calendar: TestCalendar.utc)
  let duringMonth = MonthlyStepSummaryCalculator.summary(
    for: month, stepsByDay: [:], previousStepsByDay: [previousDay: 100],
    coverage: coverage, today: firstDay, calendar: TestCalendar.utc)

  // Assert
  #expect(beforeMonth.previousMonthChange == nil)
  #expect(duringMonth.previousMonthChange == -1)
}

@Test("Orders weekday averages from the calendar's first weekday")
func monthlySummaryOrdersWeekdays() {
  // Arrange
  var calendar = TestCalendar.utc
  calendar.firstWeekday = 2
  let monday = makeDay(2026, 6, 1)
  let tuesday = makeDay(2026, 6, 2)
  let coverage = StepDataCoverage(firstAvailableDay: monday, lastSyncedDay: tuesday)

  // Act
  let summary = MonthlyStepSummaryCalculator.summary(
    for: YearMonth(year: 2026, month: 6), stepsByDay: [monday: 600],
    previousStepsByDay: [:], coverage: coverage, today: tuesday, calendar: calendar)

  // Assert
  #expect(summary.weekdayAverages.map(\.weekday) == [2, 3, 4, 5, 6, 7, 1])
  #expect(summary.weekdayAverages.map(\.averageSteps) == [600, 0, nil, nil, nil, nil, nil])
}

@Test("Picks the earliest busiest day and ignores days after today")
func monthlySummaryFindsEarliestBestDay() {
  // Arrange
  let first = makeDay(2026, 6, 1)
  let second = makeDay(2026, 6, 2)
  let future = makeDay(2026, 6, 3)
  let coverage = StepDataCoverage(firstAvailableDay: first, lastSyncedDay: future)

  // Act
  let summary = MonthlyStepSummaryCalculator.summary(
    for: YearMonth(year: 2026, month: 6),
    stepsByDay: [second: 100, first: 100, future: 1_000], previousStepsByDay: [:],
    coverage: coverage, today: second, calendar: TestCalendar.utc)

  // Assert
  #expect(summary.bestDay == DailySteps(day: first, steps: 100))
  #expect(summary.totalSteps == 200)
}

@Test("Compares daily averages across a year boundary using each month's coverage")
func monthlySummaryComparesDailyAverages() {
  // Arrange
  let december30 = makeDay(2025, 12, 30)
  let january1 = makeDay(2026, 1, 1)
  let january4 = makeDay(2026, 1, 4)
  let coverage = StepDataCoverage(firstAvailableDay: december30, lastSyncedDay: january4)

  // Act
  let summary = MonthlyStepSummaryCalculator.summary(
    for: YearMonth(year: 2026, month: 1),
    stepsByDay: [january1: 600], previousStepsByDay: [december30: 200],
    coverage: coverage, today: january4, calendar: TestCalendar.utc)

  // Assert
  #expect(summary.previousMonthChange == 0.5)
}

@Test("Omits the busiest day and comparison when both months have only zero-step days")
func monthlySummaryOmitsZeroStepHighlights() {
  // Arrange
  let today = makeDay(2026, 6, 2)
  let coverage = StepDataCoverage(firstAvailableDay: makeDay(2026, 5, 30), lastSyncedDay: today)

  // Act
  let summary = MonthlyStepSummaryCalculator.summary(
    for: YearMonth(year: 2026, month: 6), stepsByDay: [:], previousStepsByDay: [:],
    coverage: coverage, today: today, calendar: TestCalendar.utc)

  // Assert
  #expect(summary.averageStepsPerAvailableDay == 0)
  #expect(summary.bestDay == nil)
  #expect(summary.previousMonthChange == nil)
}
