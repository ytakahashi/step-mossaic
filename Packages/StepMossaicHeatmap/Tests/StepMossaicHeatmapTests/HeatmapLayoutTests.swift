import Foundation
import StepMossaicDomain
import Testing

@testable import StepMossaicHeatmap

private func dayStart(_ slot: HeatmapSlot<Day>?) -> Date? {
  guard case .day(let day, _) = slot else { return nil }
  return day.start
}

private func isPadding(_ slot: HeatmapSlot<Day>?) -> Bool {
  guard case .padding = slot else { return false }
  return true
}

@Test("Pads the first week so each day lands on its weekday column")
func layoutPadsFirstWeekByWeekday() {
  // Arrange: Jan 1 2026 is a Thursday — four padding slots before it (Sun..Wed).
  let days = (1...10).map { makeDay(2026, 1, $0) }

  // Act
  let weeks = HeatmapLayout.weeks(for: days, day: \.self, calendar: TestCalendar.sundayFirstUTC)

  // Assert
  #expect(weeks.count == 2)
  #expect(isPadding(weeks[0].slots[3]))
  // The first real day sits in the Thursday column (index 4), proving alignment.
  #expect(dayStart(weeks[0].slots[4]) == makeDay(2026, 1, 1).start)
  // The next week starts on Sunday (first column) with Jan 4.
  #expect(dayStart(weeks[1].slots[0]) == makeDay(2026, 1, 4).start)
}

@Test("Pads the final partial week to a full seven slots")
func layoutPadsTrailingWeek() {
  // Arrange: a single day produces one week padded out to seven slots.
  let weeks = HeatmapLayout.weeks(
    for: [makeDay(2026, 1, 4)], day: \.self, calendar: TestCalendar.sundayFirstUTC)

  // Assert: Jan 4 (Sunday) first, the remaining six columns padded.
  #expect(weeks.count == 1)
  #expect(weeks[0].slots.count == 7)
  #expect(dayStart(weeks[0].slots[0]) == makeDay(2026, 1, 4).start)
  #expect((1...6).allSatisfy { isPadding(weeks[0].slots[$0]) })
}

@Test("Labels a week only when its month changes")
func layoutLabelsMonthBoundaries() {
  // Arrange: span late January into February so the month label moves once.
  let days = (25...31).map { makeDay(2026, 1, $0) } + (1...7).map { makeDay(2026, 2, $0) }

  // Act
  let weeks = HeatmapLayout.weeks(for: days, day: \.self, calendar: TestCalendar.sundayFirstUTC)

  // Assert: the first week is labelled Jan; February's label appears on the first
  // week whose leading day is in February, and intervening weeks stay unlabelled.
  #expect(weeks.first?.monthLabel == "Jan")
  #expect(weeks.contains { $0.monthLabel == "Feb" })
  #expect(weeks.filter { $0.monthLabel != nil }.count == 2)
}

@Test("No cells produces no weeks")
func layoutEmptyForNoCells() {
  // Act & Assert
  #expect(
    HeatmapLayout.weeks(for: [Day](), day: \.self, calendar: TestCalendar.sundayFirstUTC).isEmpty)
}

@Test("Keeps each caller-defined element in the slot of its own day")
func layoutCarriesElements() {
  // Arrange: an element with a level but no step count, unlike `StepHeatmapCell`.
  struct LeveledDay: Equatable {
    let day: Day
    let level: StepLevel?
  }
  let elements = [
    LeveledDay(day: makeDay(2026, 1, 4), level: StepLevel(rawValue: 3)),
    LeveledDay(day: makeDay(2026, 1, 5), level: nil),
  ]

  // Act
  let weeks = HeatmapLayout.weeks(
    for: elements, day: \.day, calendar: TestCalendar.sundayFirstUTC)

  // Assert
  let placed = weeks[0].slots.prefix(2).map { slot -> LeveledDay? in
    guard case .day(let day, let element) = slot, day == element.day else { return nil }
    return element
  }
  #expect(placed == elements)
}
