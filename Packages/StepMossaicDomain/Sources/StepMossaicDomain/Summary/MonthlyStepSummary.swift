/// Step statistics for a Gregorian month, based on the available days through today.
public struct MonthlyStepSummary: Equatable, Sendable {
  /// The sum of steps across the month's available days.
  public let totalSteps: Int
  /// The daily average including available zero-step days, or zero with no coverage.
  public let averageStepsPerAvailableDay: Double
  /// The earliest day with the highest step count, or `nil` if there were no steps.
  public let bestDay: DailySteps?
  /// Fractional change in the daily average (e.g. 0.12 for a 12% increase).
  /// Absent when the selected month has no available days or the preceding
  /// month has no positive average.
  public let previousMonthChange: Double?
  /// All seven weekday averages in the calendar's week order.
  public let weekdayAverages: [WeekdayAverage]

  /// The daily average for a single weekday within the month.
  public struct WeekdayAverage: Equatable, Sendable {
    /// The calendar weekday number (Sunday = 1).
    public let weekday: Int
    /// The mean including available zero-step days, or `nil` without any available days.
    public let averageSteps: Double?
  }
}
