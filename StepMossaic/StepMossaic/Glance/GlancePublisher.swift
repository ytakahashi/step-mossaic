import Foundation
import StepMossaicDomain
import StepMossaicGlance
import WidgetKit

/// Writes the glance snapshot and its marimo image to the shared store, and asks
/// for a reload only when what is shown changed.
@MainActor
struct GlancePublisher: GlancePublishing {
  let makeSnapshot: () throws -> GlanceSnapshot?
  /// Resolved per call, so an unavailable container fails the publish instead of
  /// the app's startup.
  let makeStore: () throws -> GlanceStore
  let renderMarimo: (MarimoParameters) throws -> Data
  let reload: () -> Void
  let calendar: Calendar

  func publish() throws {
    // No step data exists any more, so nothing published may remain either.
    guard let snapshot = try makeSnapshot() else { return try clear() }
    let store = try makeStore()

    var imageName = snapshot.marimo.map {
      MarimoImageName(parameters: $0, renderVersion: GlanceMarimoRenderer.version)
    }
    var png: Data?
    var renderingFailed = false
    if let marimo = snapshot.marimo, let name = imageName, !store.hasMarimoImage(name) {
      do {
        png = try renderMarimo(marimo)
      } catch {
        // Steps and levels are still worth publishing. With no image recorded, the
        // next publish tries to render again.
        imageName = nil
        renderingFailed = true
      }
    }

    let content = GlanceContent(snapshot, marimoImage: imageName)
    // A rendered image means the stored one was missing, even if the content is equal.
    if png != nil || !isStored(content, in: store) {
      try store.save(content, marimoPNG: png, calendar: calendar)
      reload()
    }
    if renderingFailed { throw GlancePublishingError.marimoRenderingFailed }
  }

  func clear() throws {
    let store = try makeStore()
    // Reload even when removal fails part-way, since the content may be gone already.
    var needsReload = true
    defer { if needsReload { reload() } }
    needsReload = try store.clear()
  }

  /// Whether `content` is already stored. The update time alone is not a change:
  /// it would cause a write and a reload on every sync.
  private func isStored(_ content: GlanceContent, in store: GlanceStore) -> Bool {
    guard case .content(var stored) = store.load(calendar: calendar) else { return false }
    stored.updatedAt = content.updatedAt
    return stored == content
  }
}

extension GlancePublisher {
  /// The production publisher: the App Group store and the system's widgets.
  static func live(coordinator: StepSyncCoordinator, calendar: Calendar) -> GlancePublisher {
    GlancePublisher(
      makeSnapshot: coordinator.glanceSnapshot,
      makeStore: GlanceStore.appGroup,
      renderMarimo: GlanceMarimoRenderer.pngData,
      reload: { WidgetCenter.shared.reloadAllTimelines() },
      calendar: calendar
    )
  }
}
