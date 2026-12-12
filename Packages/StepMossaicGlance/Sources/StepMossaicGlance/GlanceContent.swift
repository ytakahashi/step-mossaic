import Foundation
import StepMossaicDomain

/// What the app hands to a surface outside it: a `GlanceSnapshot` whose marimo is
/// an already rendered image instead of parameters to draw.
public struct GlanceContent: Equatable, Sendable {
  /// Instant the content describes. Stored with whole-second precision.
  public var updatedAt: Date
  /// The local day treated as today when the content was captured.
  public var day: Day
  /// Steps on `day`, or `nil` when they were not available.
  public var todaySteps: Int?
  /// The rendered marimo of the month containing `day`, or `nil` when there is
  /// none to show.
  public var marimoImage: MarimoImageName?
  /// Consecutive days in chronological order, ending at `day`.
  public var recentDays: [GlanceDay]
  /// The scale the levels in `recentDays` are ranked on.
  public var levelScale: StepLevelScale

  public init(
    updatedAt: Date,
    day: Day,
    todaySteps: Int?,
    marimoImage: MarimoImageName?,
    recentDays: [GlanceDay],
    levelScale: StepLevelScale
  ) {
    self.updatedAt = updatedAt
    self.day = day
    self.todaySteps = todaySteps
    self.marimoImage = marimoImage
    self.recentDays = recentDays
    self.levelScale = levelScale
  }

  /// Replaces the snapshot's marimo parameters with the image rendered from them.
  ///
  /// Pass `nil` when there is no marimo or it could not be rendered; the rest of
  /// the content stays usable.
  public init(_ snapshot: GlanceSnapshot, marimoImage: MarimoImageName?) {
    self.init(
      updatedAt: snapshot.updatedAt,
      day: snapshot.day,
      todaySteps: snapshot.todaySteps,
      marimoImage: marimoImage,
      recentDays: snapshot.recentDays,
      levelScale: snapshot.levelScale
    )
  }
}
