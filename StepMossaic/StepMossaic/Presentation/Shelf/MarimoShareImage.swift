import CoreTransferable
import StepMossaicDomain
import SwiftUI
import UniformTypeIdentifiers

/// A frozen month's PNG. The full image is rendered only when the share system
/// requests the export.
nonisolated struct MarimoShareImage: Transferable {
  let marimo: FrozenMarimo
  let detail: MonthDetail?
  let monthTitle: String
  let locale: Locale

  static var transferRepresentation: some TransferRepresentation {
    DataRepresentation(exportedContentType: .png) { image in
      try await image.pngData()
    }
    .suggestedFileName { "Step Mossaic \($0.marimo.yearMonth.storageKey).png" }
  }

  /// Supplies a small preview without requesting the full-quality card.
  var thumbnail: Thumbnail {
    Thumbnail(marimo: marimo)
  }

  /// Renders the 1080 × 1350 PNG handed to the share destination.
  @MainActor
  func pngData() throws -> Data {
    try Self.renderPNG(
      MarimoShareCard(marimo: marimo, monthTitle: monthTitle, detail: detail)
        .environment(\.locale, locale),
      scale: 3
    )
  }

  /// The share preview uses the same light background and shelf texture as a thumbnail.
  struct Thumbnail: Transferable {
    let marimo: FrozenMarimo

    static var transferRepresentation: some TransferRepresentation {
      DataRepresentation(exportedContentType: .png) { thumbnail in
        try await thumbnail.pngData()
      }
    }

    /// Renders the small PNG shown in the share preview.
    @MainActor
    func pngData() throws -> Data {
      try MarimoShareImage.renderPNG(
        MarimoView(parameters: marimo.parameters, style: .shelf)
          .frame(width: 72, height: 72)
          .background(Color.white),
        scale: 2
      )
    }
  }

  /// Reports a failed render to the share system instead of exporting an empty image.
  private enum RenderError: Error {
    case pngEncodingFailed
  }

  @MainActor
  private static func renderPNG(_ content: some View, scale: CGFloat) throws -> Data {
    let renderer = ImageRenderer(content: content.environment(\.colorScheme, .light))
    renderer.scale = scale
    renderer.isOpaque = true
    guard let data = renderer.uiImage?.pngData() else { throw RenderError.pngEncodingFailed }
    return data
  }
}
