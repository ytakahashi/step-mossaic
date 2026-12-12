import Foundation

/// The data a glanceable surface outside the app shows, captured at one instant.
///
/// Such a surface cannot read the step cache itself, so this carries results
/// already computed by the same rules as Home rather than inputs to recompute.
public struct GlanceSnapshot: Equatable, Sendable {
  /// Instant the snapshot describes; `day` and `month` both contain it.
  public var updatedAt: Date
  /// The local day treated as today.
  public var day: Day
  /// Steps on `day`, or `nil` when `day` is outside coverage. An available day
  /// without samples is `0`.
  public var todaySteps: Int?
  /// The month `marimo` belongs to.
  public var month: YearMonth
  /// The month's growing marimo, or `nil` when it has no available day yet.
  public var marimo: MarimoParameters?
  /// Consecutive days in chronological order, from the start of a calendar week
  /// through `day`.
  public var recentDays: [GlanceDay]
  /// The scale the levels in `recentDays` are ranked on, so they can be shaded
  /// without assuming how many levels exist.
  public var levelScale: StepLevelScale

  public init(
    updatedAt: Date,
    day: Day,
    todaySteps: Int?,
    month: YearMonth,
    marimo: MarimoParameters?,
    recentDays: [GlanceDay],
    levelScale: StepLevelScale
  ) {
    self.updatedAt = updatedAt
    self.day = day
    self.todaySteps = todaySteps
    self.month = month
    self.marimo = marimo
    self.recentDays = recentDays
    self.levelScale = levelScale
  }
}

/// A day's activity level without its step count, so past daily totals are not
/// copied outside the step cache.
public struct GlanceDay: Equatable, Sendable {
  public var day: Day
  /// The day's level, or `nil` when no data is available. An available 0-step
  /// day is `.empty`.
  public var level: StepLevel?

  public init(day: Day, level: StepLevel?) {
    self.day = day
    self.level = level
  }
}
