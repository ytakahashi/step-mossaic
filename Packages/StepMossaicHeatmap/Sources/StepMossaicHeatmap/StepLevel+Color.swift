import StepMossaicDomain
import SwiftUI

extension StepLevel? {
  /// The fill for a heatmap day of this level, where `nil` means no data.
  ///
  /// Keyed by level alone so a surface that holds no step counts shades a day
  /// exactly like one that does.
  ///
  /// Three visually distinct families keep the domain's states readable at a
  /// glance: unavailable (no data) is the faintest, an available 0-step day is a
  /// neutral grey (deliberately not "no data"), and positive days ramp green by
  /// rank so relative activity reads as depth of color.
  public func heatmapFill(positiveLevelCount: Int) -> Color {
    guard let level = self else { return Color.secondary.opacity(0.06) }
    guard level > .empty else { return Color.secondary.opacity(0.18) }
    // Ramp opacity across the rank so the darkest level reads as the busiest day.
    let fraction = Double(level.rawValue) / Double(max(positiveLevelCount, 1))
    return Color.green.opacity(0.25 + 0.6 * fraction)
  }
}

extension StepHeatmapCellState {
  /// The fill for a heatmap cell, determined only by its level.
  public func fill(positiveLevelCount: Int) -> Color {
    let level: StepLevel? =
      switch self {
      case .unavailable: nil
      case .available(_, let level): level
      }
    return level.heatmapFill(positiveLevelCount: positiveLevelCount)
  }
}
