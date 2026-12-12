import Foundation
import StepMossaicDomain

/// One week of the heatmap, drawn as a row: seven slots left-to-right by weekday.
/// Weeks stack top-to-bottom, oldest first.
public struct HeatmapWeek<Element>: Identifiable {
  /// Week index from the start of the range; stable for `ForEach`.
  public let id: Int
  /// Exactly seven slots, ordered by weekday from the calendar's `firstWeekday`.
  public let slots: [HeatmapSlot<Element>]
  /// Short month name shown on the left axis when this week begins a new month;
  /// `nil` for weeks that continue the previous month.
  public let monthLabel: String?
}

extension HeatmapWeek: Sendable where Element: Sendable {}

/// A single position in the weekday-aligned grid: a real day with the caller's
/// element for it, or padding that fills the partial first and last weeks.
public enum HeatmapSlot<Element>: Identifiable {
  case day(Day, Element)
  case padding(Int)

  public var id: String {
    switch self {
    case .day(let day, _): "day-\(day.start.timeIntervalSinceReferenceDate)"
    case .padding(let index): "padding-\(index)"
    }
  }
}

extension HeatmapSlot: Sendable where Element: Sendable {}

/// Arranges chronological daily elements into weekday-aligned week rows: each row
/// is a calendar week, each column a weekday, oldest week on top.
///
/// Kept separate from the view so the alignment rule (leading/trailing padding,
/// weekday offset, month labelling) is a pure function that can be unit tested.
public enum HeatmapLayout {
  /// Lays out `elements` as full seven-slot weeks, oldest first.
  ///
  /// Placement depends only on the day, so each surface can lay out its own daily
  /// data without converting it to another surface's type.
  ///
  /// - `day` returns the local day an element belongs to.
  /// - `elements` must be consecutive days in chronological order.
  /// - Partial first and last weeks are filled with padding.
  /// - Empty input yields no weeks.
  public static func weeks<Element>(
    for elements: [Element],
    day: (Element) -> Day,
    calendar: Calendar
  ) -> [HeatmapWeek<Element>] {
    guard let first = elements.first else { return [] }

    // Pad the first week so the first day sits under its weekday column, and the
    // last week so every row has a full seven slots.
    let leading = weekdayOffset(day(first), calendar: calendar)
    var slots: [HeatmapSlot<Element>] = (0..<leading).map { .padding($0) }
    slots += elements.map { .day(day($0), $0) }
    let remainder = slots.count % 7
    if remainder != 0 {
      let trailingBase = slots.count
      slots += (0..<(7 - remainder)).map { .padding(trailingBase + $0) }
    }

    let shortMonths = calendar.shortMonthSymbols
    var lastLabeledMonth: Int?

    return stride(from: 0, to: slots.count, by: 7).enumerated().map { index, start in
      let weekSlots = Array(slots[start..<start + 7])

      // Label the week with its month only when the month changes, keyed off the
      // week's first real day; this marks where each month begins down the axis.
      var monthLabel: String?
      if let firstDay = weekSlots.lazy.compactMap(\.day).first {
        let month = calendar.component(.month, from: firstDay.start)
        if month != lastLabeledMonth {
          monthLabel = shortMonths[month - 1]
          lastLabeledMonth = month
        }
      }

      return HeatmapWeek(id: index, slots: weekSlots, monthLabel: monthLabel)
    }
  }

  /// Column index (0-based from `firstWeekday`) a day occupies within its week.
  static func weekdayOffset(_ day: Day, calendar: Calendar) -> Int {
    (calendar.component(.weekday, from: day.start) - calendar.firstWeekday + 7) % 7
  }

  /// Number of week columns a range occupies — its day span plus the weekday
  /// padding before the first day, rounded up to whole weeks. Lets the view size
  /// cells to a target span without building the cells.
  public static func weekCount(for interval: DayInterval, calendar: Calendar) -> Int {
    let leading = weekdayOffset(interval.start, calendar: calendar)
    let days = interval.days(calendar: calendar).count
    return Int((Double(leading + days) / 7.0).rounded(.up))
  }
}

extension HeatmapSlot {
  /// The slot's day, or `nil` for padding.
  fileprivate var day: Day? {
    guard case .day(let day, _) = self else { return nil }
    return day
  }
}

extension Calendar {
  /// Single-letter weekday symbols ordered from `firstWeekday`, so a grid's row
  /// axis matches the column layout regardless of the locale's week start.
  public var orderedVeryShortWeekdaySymbols: [String] {
    let symbols = veryShortWeekdaySymbols
    let offset = firstWeekday - 1
    return Array(symbols[offset...] + symbols[..<offset])
  }
}
