import Foundation
import StepMossaicDomain

/// Decides the timeline for a load result.
public enum GlanceTimelineBuilder {
  private static let retryInterval: TimeInterval = 15 * 60

  /// Builds the timeline starting at `now`.
  ///
  /// - Content captured today shows as is, then switches at the next local midnight
  ///   to how it reads once its day has passed.
  /// - Content from any other day already reads that way.
  /// - Only an unreadable file is retried; everything else waits for the app.
  ///
  /// `calendar` must be the one `result` was loaded with.
  public static func timeline(
    for result: GlanceStore.LoadResult,
    now: Date,
    calendar: Calendar
  ) -> GlanceTimeline {
    switch result {
    case .content(let content):
      let today = Day(containing: now, calendar: calendar)
      var dates = [now]
      if content.day == today {
        dates.append(today.adding(days: 1, calendar: calendar).start)
      }
      return GlanceTimeline(
        entries: dates.map {
          GlanceEntry(
            date: $0, state: .content(GlanceDisplay(content, at: $0, calendar: calendar)))
        },
        refresh: .never
      )
    case .noData:
      return GlanceTimeline(entries: [GlanceEntry(date: now, state: .noData)], refresh: .never)
    case .unreadable:
      return GlanceTimeline(
        entries: [GlanceEntry(date: now, state: .noData)],
        refresh: .after(now.addingTimeInterval(retryInterval))
      )
    }
  }
}
