import Foundation

/// Selectable span a heatmap covers, anchored at today.
///
/// Levels are ranked within the span they are generated over, so surfaces that
/// must show the same shades have to share the same range.
public enum HeatmapRange: CaseIterable, Identifiable, Sendable {
  case month
  case threeMonths
  case year

  public var id: Self { self }

  /// Calendar months the span reaches back from today.
  private var monthsBack: Int {
    switch self {
    case .month: 1
    case .threeMonths: 3
    case .year: 12
    }
  }

  /// The display interval ending today, reaching back `monthsBack` months.
  ///
  /// The start is shifted one day past the month boundary so the window length is
  /// the span itself rather than the span plus the anchor day.
  public func interval(endingAt today: Day, calendar: Calendar) -> DayInterval {
    let monthBoundary = calendar.date(byAdding: .month, value: -monthsBack, to: today.start)!
    let start = Day(containing: monthBoundary, calendar: calendar).adding(
      days: 1, calendar: calendar)
    return DayInterval(start: start, end: today)
  }
}
