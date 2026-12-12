import Foundation
import StepMossaicDomain

/// The stored JSON form of `GlanceContent`.
///
/// Kept apart from the domain types so that changing them does not silently
/// change the file format shared between the app and its extension.
struct GlanceDocument: Codable {
  static let currentSchemaVersion = 1

  struct RecentDay: Codable {
    var day: String
    var level: Int?
  }

  var schemaVersion: Int
  var updatedAt: Date
  var day: String
  var todaySteps: Int?
  var marimoImage: String?
  var positiveLevelCount: Int
  var recentDays: [RecentDay]

  init(_ content: GlanceContent, calendar: Calendar) {
    schemaVersion = Self.currentSchemaVersion
    updatedAt = content.updatedAt
    day = DayKey.string(for: content.day, calendar: calendar)
    todaySteps = content.todaySteps
    marimoImage = content.marimoImage?.fileName
    positiveLevelCount = content.levelScale.positiveLevelCount
    recentDays = content.recentDays.map {
      RecentDay(
        day: DayKey.string(for: $0.day, calendar: calendar), level: $0.level?.rawValue)
    }
  }

  /// Returns the content, or `nil` when any value is not one the app could have
  /// written.
  ///
  /// Every range is checked here because the domain initializers trap on invalid
  /// values, and a damaged file must not crash the reader.
  func content(calendar: Calendar) -> GlanceContent? {
    guard schemaVersion == Self.currentSchemaVersion,
      positiveLevelCount >= 1,
      todaySteps.map({ $0 >= 0 }) ?? true,
      let day = DayKey.day(from: day, calendar: calendar),
      let recentDays = decodedRecentDays(endingAt: day, calendar: calendar)
    else { return nil }

    var image: MarimoImageName?
    if let marimoImage {
      guard let name = MarimoImageName(fileName: marimoImage) else { return nil }
      image = name
    }

    return GlanceContent(
      updatedAt: updatedAt,
      day: day,
      todaySteps: todaySteps,
      marimoImage: image,
      recentDays: recentDays,
      levelScale: StepLevelScale(positiveLevelCount: positiveLevelCount)
    )
  }

  private func decodedRecentDays(endingAt lastDay: Day, calendar: Calendar) -> [GlanceDay]? {
    guard recentDays.count <= GlanceSnapshotBuilder.maximumRecentDayCount else { return nil }

    var result: [GlanceDay] = []
    for entry in recentDays {
      guard let day = DayKey.day(from: entry.day, calendar: calendar),
        entry.level.map({ (0...positiveLevelCount).contains($0) }) ?? true
      else { return nil }
      // The weekly layout places days by position, so a gap would shift the rest.
      if let previous = result.last, day != previous.day.adding(days: 1, calendar: calendar) {
        return nil
      }
      result.append(GlanceDay(day: day, level: entry.level.map(StepLevel.init(rawValue:))))
    }
    return result.last?.day == lastDay ? result : nil
  }
}
