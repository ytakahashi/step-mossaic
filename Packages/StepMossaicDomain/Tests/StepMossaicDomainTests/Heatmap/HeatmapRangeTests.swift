import Foundation
import Testing

@testable import StepMossaicDomain

@Test(
  "A range ends today and starts the day after the month boundary",
  arguments: [
    (HeatmapRange.month, makeDay(2026, 5, 29)),
    (.threeMonths, makeDay(2026, 3, 29)),
    (.year, makeDay(2025, 6, 29)),
  ])
func heatmapRangeInterval(range: HeatmapRange, expectedStart: Day) {
  // Arrange
  let today = makeDay(2026, 6, 28)

  // Act
  let interval = range.interval(endingAt: today, calendar: TestCalendar.utc)

  // Assert
  #expect(interval == DayInterval(start: expectedStart, end: today))
}
