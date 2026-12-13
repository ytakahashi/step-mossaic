import Foundation
import StepMossaicDomain
import StepMossaicGlance
import UIKit

/// Made-up content for the widget gallery and previews.
enum GlanceSample {
  /// Levels of five full weeks, oldest first; the current week uses as many as it
  /// has days.
  private static let levels = [
    1, 2, 2, 3, 1, 4, 2,
    2, 3, 1, 2, 2, 3, 0,
    1, 2, 4, 3, 2, 1, 3,
    2, 2, 3, 1, 3, 4, 2,
    1, 3, 2, 4, 2, 3, 2,
  ]

  /// The sample as captured at `date`.
  static func content(at date: Date, calendar: Calendar) -> GlanceContent {
    let today = Day(containing: date, calendar: calendar)
    let dayCount = levels.count - 6 + today.weekdayOffset(calendar: calendar)
    return GlanceContent(
      updatedAt: date,
      day: today,
      todaySteps: 3_412,
      marimoImage: nil,
      recentDays: levels.prefix(dayCount).enumerated().map { index, level in
        GlanceDay(
          day: today.adding(days: index - (dayCount - 1), calendar: calendar),
          level: StepLevel(rawValue: level))
      },
      levelScale: StepLevelScale(positiveLevelCount: 4)
    )
  }

  static func entry(at date: Date, calendar: Calendar) -> GlanceWidgetEntry {
    let timeline = GlanceTimelineBuilder.timeline(
      for: .content(content(at: date, calendar: calendar)), now: date, calendar: calendar)
    return GlanceWidgetEntry(timeline.entries[0], marimo: marimo)
  }

  /// Rendered ahead of time, because the extension never draws a marimo itself.
  static var marimo: UIImage? { UIImage(named: "SampleMarimo") }
}
