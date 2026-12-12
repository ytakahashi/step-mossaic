import Foundation
import Testing

@testable import StepMossaicDomain

@Test(
  "The weekday offset counts from the calendar's first weekday",
  arguments: [(firstWeekday: 1, sunday: 0, monday: 1), (firstWeekday: 2, sunday: 6, monday: 0)])
func weekdayOffsetFollowsFirstWeekday(firstWeekday: Int, sunday: Int, monday: Int) {
  // Arrange
  var calendar = TestCalendar.utc
  calendar.firstWeekday = firstWeekday

  // Act & Assert: June 28, 2026 is a Sunday.
  #expect(makeDay(2026, 6, 28).weekdayOffset(calendar: calendar) == sunday)
  #expect(makeDay(2026, 6, 29).weekdayOffset(calendar: calendar) == monday)
}
