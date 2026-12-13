import StepMossaicDomain
import SwiftUI

/// Renders the marimo image shown outside the app.
///
/// Drawn in the app because rendering in a widget extension comes close to its
/// memory limit.
@MainActor
enum GlanceMarimoRenderer {
  /// Revision of the marimo's look. Raise it when the same parameters draw
  /// differently, so images rendered by an earlier release are replaced.
  static let version = 1

  /// Renders a 360 × 360 px PNG with a transparent background. One image serves
  /// every widget size and appearance, as the marimo's colors do not adapt.
  static func pngData(for parameters: MarimoParameters) throws -> Data {
    try PNGRenderer.pngData(
      of: MarimoView(parameters: parameters, style: .shelf).frame(width: 120, height: 120),
      scale: 3,
      isOpaque: false
    )
  }
}
