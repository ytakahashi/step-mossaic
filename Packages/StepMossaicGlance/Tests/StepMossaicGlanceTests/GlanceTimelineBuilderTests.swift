import Foundation
import StepMossaicDomain
import Testing

@testable import StepMossaicGlance

private func display(_ entry: GlanceEntry?) -> GlanceDisplay? {
  guard case .content(let display) = entry?.state else { return nil }
  return display
}

@Test("Today's content shows now and loses its steps at the next midnight")
func timelineSwitchesAtMidnight() throws {
  // Arrange
  let calendar = makeCalendar()
  let updatedAt = makeDate(2026, 12, 12, 9, 41)
  let now = makeDate(2026, 12, 12, 18)
  let content = makeContent(at: updatedAt)

  // Act
  let timeline = GlanceTimelineBuilder.timeline(
    for: .content(content), now: now, calendar: calendar)

  // Assert
  #expect(timeline.refresh == .never)
  #expect(timeline.entries.map(\.date) == [now, makeDate(2026, 12, 13, 0)])
  let today = try #require(display(timeline.entries.first))
  #expect(today.todaySteps == 3_412)
  #expect(today.updatedAt == updatedAt)
  #expect(today.isMarimoMonthCurrent)
  let tomorrow = try #require(display(timeline.entries.last))
  #expect(tomorrow.todaySteps == nil)
  #expect(tomorrow.updatedAt == nil)
  // Same month, so the marimo still needs no month name.
  #expect(tomorrow.isMarimoMonthCurrent)
  // The heatmap stays as captured instead of gaining a guessed day.
  #expect(tomorrow.recentDays == content.recentDays)
}

@Test("Content from an earlier day shows a single entry without steps")
func timelineForEarlierDay() throws {
  // Arrange
  let now = makeDate(2026, 12, 14, 8)

  // Act
  let timeline = GlanceTimelineBuilder.timeline(
    for: .content(makeContent(at: makeDate(2026, 12, 12))), now: now, calendar: makeCalendar())

  // Assert
  #expect(timeline.refresh == .never)
  #expect(timeline.entries.map(\.date) == [now])
  let shown = try #require(display(timeline.entries.first))
  #expect(shown.todaySteps == nil)
  #expect(shown.updatedAt == nil)
}

@Test("The marimo keeps its own month once the month rolls over")
func timelineAcrossMonthEnd() throws {
  // Arrange
  let content = makeContent(at: makeDate(2026, 11, 30))

  // Act
  let timeline = GlanceTimelineBuilder.timeline(
    for: .content(content), now: makeDate(2026, 11, 30, 23), calendar: makeCalendar())

  // Assert
  let displays = timeline.entries.compactMap(display)
  #expect(displays.map(\.isMarimoMonthCurrent) == [true, false])
  #expect(displays.allSatisfy { $0.marimoMonth == YearMonth(year: 2026, month: 11) })
}

@Test(
  "The switch happens at local midnight on days that are not 24 hours long",
  arguments: [(month: 3, day: 8, hours: 23), (month: 11, day: 1, hours: 25)])
func timelineAcrossDST(month: Int, day: Int, hours: Int) {
  // Arrange: the 2026 DST changes in New York, starting from that day's midnight.
  let calendar = makeCalendar("America/New_York")
  let now = makeDate(2026, month, day, 0, calendar: calendar)

  // Act
  let timeline = GlanceTimelineBuilder.timeline(
    for: .content(makeContent(at: now, calendar: calendar)), now: now, calendar: calendar)

  // Assert
  #expect(timeline.entries.last?.date == now.addingTimeInterval(TimeInterval(hours * 3_600)))
}

@Test("Missing data waits for the app, while an unreadable file is retried")
func timelineWithoutContent() {
  // Arrange
  let now = makeDate(2026, 12, 12)
  let entries = [GlanceEntry(date: now, state: .noData)]

  // Act
  let noData = GlanceTimelineBuilder.timeline(for: .noData, now: now, calendar: makeCalendar())
  let unreadable = GlanceTimelineBuilder.timeline(
    for: .unreadable, now: now, calendar: makeCalendar())

  // Assert
  #expect(noData == GlanceTimeline(entries: entries, refresh: .never))
  #expect(
    unreadable
      == GlanceTimeline(entries: entries, refresh: .after(makeDate(2026, 12, 12, 12, 15))))
}
