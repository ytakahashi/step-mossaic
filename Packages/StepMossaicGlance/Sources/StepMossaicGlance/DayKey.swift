import Foundation
import StepMossaicDomain

/// Converts a `Day` to and from a Gregorian `yyyy-MM-dd` string.
///
/// `Day` holds an instant, which falls on another local day once the time zone
/// changes. The string keeps the calendar date itself, whatever zone reads it.
enum DayKey {
  static func string(for day: Day, calendar: Calendar) -> String {
    let parts = calendar.stepMossaicGregorian.dateComponents(
      [.year, .month, .day], from: day.start)
    return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
  }

  /// Returns the day in `calendar`'s time zone, or `nil` unless `string` is a real
  /// date in exactly the form `string(for:calendar:)` writes.
  static func day(from string: String, calendar: Calendar) -> Day? {
    let fields = string.split(separator: "-", omittingEmptySubsequences: false)
    guard fields.count == 3,
      let year = Int(fields[0]), let month = Int(fields[1]), let dayOfMonth = Int(fields[2])
    else { return nil }

    // Noon exists on every day, while midnight can be skipped by a DST change.
    let components = DateComponents(year: year, month: month, day: dayOfMonth, hour: 12)
    guard let date = calendar.stepMossaicGregorian.date(from: components) else { return nil }
    let day = Day(containing: date, calendar: calendar)
    // `Calendar` rolls February 30 over into March, so re-encoding must reproduce
    // the input. This also rejects unpadded fields.
    return self.string(for: day, calendar: calendar) == string ? day : nil
  }
}
