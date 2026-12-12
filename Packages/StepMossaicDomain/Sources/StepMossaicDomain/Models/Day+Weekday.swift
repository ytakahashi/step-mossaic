import Foundation

extension Day {
  /// Days since the start of the receiver's week: `0` on the calendar's
  /// `firstWeekday`, up to `6` on the last day of the week.
  ///
  /// The single definition of where a week begins, so a range cut at a week
  /// boundary lines up with the grid that draws it.
  public func weekdayOffset(calendar: Calendar) -> Int {
    (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
  }
}
