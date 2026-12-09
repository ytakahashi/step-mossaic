import Foundation

/// Computes monthly step statistics independently of chart layout or storage.
public enum MonthlyStepSummaryCalculator {
  /// Summarizes `month` and compares its daily average with the preceding month.
  ///
  /// The two maps supply cached step counts for their respective months. Only
  /// covered days through `today` contribute, and missing covered days count as zero.
  public static func summary(
    for month: YearMonth,
    stepsByDay: [Day: Int],
    previousStepsByDay: [Day: Int],
    coverage: StepDataCoverage,
    today: Day,
    calendar: Calendar
  ) -> MonthlyStepSummary {
    let coverage = coverage.clipped(through: today)
    let current = availableDays(
      in: month, stepsByDay: stepsByDay, coverage: coverage, calendar: calendar)
    let previous = availableDays(
      in: month.previous(), stepsByDay: previousStepsByDay, coverage: coverage, calendar: calendar)
    let total = current.lazy.map(\.steps).reduce(0, +)
    let average = current.isEmpty ? 0 : Double(total) / Double(current.count)
    let previousAverage = averageSteps(previous)
    let change: Double?
    if !current.isEmpty, let previousAverage, previousAverage > 0 {
      change = (average - previousAverage) / previousAverage
    } else {
      change = nil
    }

    // Days are chronological. A strictly higher count preserves the first day of a tie.
    var bestDay: DailySteps?
    for log in current where log.steps > (bestDay?.steps ?? 0) {
      bestDay = log
    }

    let daysByWeekday = Dictionary(grouping: current) {
      calendar.component(.weekday, from: $0.day.start)
    }
    let weekdayAverages = (0..<7).map { offset in
      let weekday = (calendar.firstWeekday - 1 + offset) % 7 + 1
      return MonthlyStepSummary.WeekdayAverage(
        weekday: weekday, averageSteps: averageSteps(daysByWeekday[weekday] ?? []))
    }

    return MonthlyStepSummary(
      totalSteps: total,
      averageStepsPerAvailableDay: average,
      bestDay: bestDay,
      previousMonthChange: change,
      weekdayAverages: weekdayAverages
    )
  }

  private static func availableDays(
    in month: YearMonth,
    stepsByDay: [Day: Int],
    coverage: StepDataCoverage,
    calendar: Calendar
  ) -> [DailySteps] {
    month.interval(calendar: calendar).days(calendar: calendar).compactMap { day in
      coverage.steps(on: day, in: stepsByDay).map { DailySteps(day: day, steps: $0) }
    }
  }

  private static func averageSteps(_ days: [DailySteps]) -> Double? {
    guard !days.isEmpty else { return nil }
    return Double(days.lazy.map(\.steps).reduce(0, +)) / Double(days.count)
  }
}
