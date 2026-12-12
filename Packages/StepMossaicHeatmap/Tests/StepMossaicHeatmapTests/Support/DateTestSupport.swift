import Foundation
import StepMossaicDomain

/// Deterministic calendars shared by the heatmap tests.
enum TestCalendar {
  /// UTC calendar with Sunday as the first weekday and a fixed English locale, so
  /// weekday offsets and month-symbol labels are deterministic across machines.
  static let sundayFirstUTC: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 1
    calendar.locale = Locale(identifier: "en_US_POSIX")
    return calendar
  }()
}

/// The `Day` for a calendar date under the fixed UTC calendar.
func makeDay(_ year: Int, _ month: Int, _ day: Int) -> Day {
  let calendar = TestCalendar.sundayFirstUTC
  let date = calendar.date(from: DateComponents(year: year, month: month, day: day))!
  return Day(containing: date, calendar: calendar)
}
