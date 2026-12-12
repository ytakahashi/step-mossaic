import Foundation
import StepMossaicDomain

/// What to show from which instant, and when to ask again.
public struct GlanceTimeline: Equatable, Sendable {
  public enum Refresh: Equatable, Sendable {
    /// Wait for the app to request a reload.
    case never
    case after(Date)
  }

  /// In chronological order; never empty.
  public var entries: [GlanceEntry]
  public var refresh: Refresh
}

public struct GlanceEntry: Equatable, Sendable {
  public enum State: Equatable, Sendable {
    case noData
    case content(GlanceDisplay)
  }

  /// Instant from which `state` applies.
  public var date: Date
  public var state: State
}

/// Stored content as it should read on a given day.
public struct GlanceDisplay: Equatable, Sendable {
  /// Today's steps, or `nil` when they are not known.
  public var todaySteps: Int?
  /// When `todaySteps` was current, or `nil` once the content's day has passed.
  public var updatedAt: Date?
  public var marimoImage: MarimoImageName?
  /// The month the marimo belongs to.
  public var marimoMonth: YearMonth
  /// Whether `marimoMonth` is the month being shown in. When `false`, the marimo
  /// needs its month named.
  public var isMarimoMonthCurrent: Bool
  /// Days up to the one the content was captured on; later days are not filled in.
  public var recentDays: [GlanceDay]
  public var levelScale: StepLevelScale

  /// Resolves how `content` reads at `date`.
  init(_ content: GlanceContent, at date: Date, calendar: Calendar) {
    let isSameDay = Day(containing: date, calendar: calendar) == content.day
    todaySteps = isSameDay ? content.todaySteps : nil
    updatedAt = isSameDay ? content.updatedAt : nil
    marimoImage = content.marimoImage
    marimoMonth = YearMonth(date: content.day.start, calendar: calendar)
    isMarimoMonthCurrent = marimoMonth == YearMonth(date: date, calendar: calendar)
    recentDays = content.recentDays
    levelScale = content.levelScale
  }
}
