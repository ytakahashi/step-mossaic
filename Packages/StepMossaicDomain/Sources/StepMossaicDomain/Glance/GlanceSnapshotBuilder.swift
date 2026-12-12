import Foundation

/// Assembles a `GlanceSnapshot` from cached steps.
public enum GlanceSnapshotBuilder {
  /// Calendar weeks in `recentDays`, counting the current, possibly partial, one.
  private static let weekCount = 5
  /// The most days `recentDays` can hold: every week complete.
  public static let maximumRecentDayCount = weekCount * 7

  /// The days whose steps `snapshot` needs to rank levels for `today`.
  ///
  /// Matches the range Home opens on, so the levels agree with it.
  public static func requiredInterval(endingAt today: Day, calendar: Calendar) -> DayInterval {
    HeatmapRange.threeMonths.interval(endingAt: today, calendar: calendar)
  }

  /// Builds the snapshot for the local day containing `date`.
  ///
  /// - Returns `nil` when coverage has no available day at all.
  /// - `stepsByDay` must hold the cached steps within `requiredInterval`.
  /// - `marimo` must be the growing marimo of the month containing `date`.
  /// - `recentDays` spans five calendar weeks aligned to `calendar.firstWeekday`
  ///   and ends at today, without padding the rest of the week.
  public static func snapshot(
    at date: Date,
    stepsByDay: [Day: Int],
    marimo: MarimoParameters?,
    coverage: StepDataCoverage,
    calendar: Calendar,
    levelScale: StepLevelScale
  ) -> GlanceSnapshot? {
    guard coverage.firstAvailableDay != nil else { return nil }

    let today = Day(containing: date, calendar: calendar)
    // Rank over the full range and cut afterwards: levels are relative to the
    // generated interval, so generating only the recent weeks would shift them.
    let heatmap = StepHeatmapGenerator.heatmap(
      for: requiredInterval(endingAt: today, calendar: calendar),
      stepsByDay: stepsByDay,
      coverage: coverage,
      calendar: calendar,
      levelScale: levelScale
    )
    let daysBack = (weekCount - 1) * 7 + today.weekdayOffset(calendar: calendar)
    let firstRecentDay = today.adding(days: -daysBack, calendar: calendar)

    return GlanceSnapshot(
      updatedAt: date,
      day: today,
      todaySteps: coverage.steps(on: today, in: stepsByDay),
      month: YearMonth(date: date, calendar: calendar),
      marimo: marimo,
      recentDays: heatmap.cells
        .filter { $0.day >= firstRecentDay }
        .map { GlanceDay(day: $0.day, level: $0.state.level) },
      levelScale: levelScale
    )
  }
}

extension StepHeatmapCellState {
  fileprivate var level: StepLevel? {
    switch self {
    case .unavailable: nil
    case .available(_, let level): level
    }
  }
}
