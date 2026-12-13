import SwiftUI

/// Renders a view offscreen to PNG data, always in the light appearance so the
/// result does not depend on the device's setting.
@MainActor
enum PNGRenderer {
  enum RenderError: Error {
    case pngEncodingFailed
  }

  /// Throws instead of returning an empty image when rendering fails.
  static func pngData(of content: some View, scale: CGFloat, isOpaque: Bool) throws -> Data {
    let renderer = ImageRenderer(content: content.environment(\.colorScheme, .light))
    renderer.scale = scale
    renderer.isOpaque = isOpaque
    guard let data = renderer.uiImage?.pngData() else { throw RenderError.pngEncodingFailed }
    return data
  }
}
