#if DEBUG
  import Foundation
  import StepMossaicGlance
  import SwiftUI
  import WidgetKit

  /// Every state the widget can be in, in the order of the preview timeline.
  private enum PreviewEntries {
    static let calendar = Calendar.current
    static let capturedAt = calendar.date(
      from: DateComponents(year: 2026, month: 11, day: 29, hour: 9, minute: 41))!

    static let today = GlanceSample.entry(at: capturedAt, calendar: calendar)
    static let nextDay = entry(daysLater: 1)
    static let nextMonth = entry(daysLater: 2)
    static let missingImage = GlanceWidgetEntry(
      GlanceEntry.make(for: .content(content), at: capturedAt, calendar: calendar), marimo: nil)
    static let noData = GlanceWidgetEntry(
      GlanceEntry.make(for: .noData, at: capturedAt, calendar: calendar), marimo: nil)

    private static let content = GlanceSample.content(at: capturedAt, calendar: calendar)

    private static func entry(daysLater days: Int) -> GlanceWidgetEntry {
      let date = calendar.date(byAdding: .day, value: days, to: capturedAt)!
      return GlanceWidgetEntry(
        GlanceEntry.make(for: .content(content), at: date, calendar: calendar),
        marimo: GlanceSample.marimo)
    }
  }

  extension GlanceEntry {
    fileprivate static func make(
      for result: GlanceStore.LoadResult, at date: Date, calendar: Calendar
    ) -> GlanceEntry {
      GlanceTimelineBuilder.timeline(for: result, now: date, calendar: calendar).entries[0]
    }
  }

  #Preview("Small", as: .systemSmall) {
    StepMossaicWidget()
  } timeline: {
    PreviewEntries.today
    PreviewEntries.nextDay
    PreviewEntries.nextMonth
    PreviewEntries.missingImage
    PreviewEntries.noData
  }

  #Preview("Medium", as: .systemMedium) {
    StepMossaicWidget()
  } timeline: {
    PreviewEntries.today
    PreviewEntries.nextDay
    PreviewEntries.nextMonth
    PreviewEntries.missingImage
    PreviewEntries.noData
  }
#endif
