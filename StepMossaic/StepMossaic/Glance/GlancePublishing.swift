/// Publishes the cached step data to the surfaces outside the app.
///
/// `StepSyncModel` drives this at fixed points of its lifecycle without knowing
/// what is published or where.
@MainActor
protocol GlancePublishing {
  /// Publishes the settled cache; unchanged content causes no write or reload.
  ///
  /// Throws `GlancePublishingError.marimoRenderingFailed` after publishing
  /// everything but the marimo. Any other error leaves the previous data in place.
  func publish() throws
  /// Removes published data and reloads the surfaces that showed it.
  func clear() throws
}

enum GlancePublishingError: Error {
  case marimoRenderingFailed
}

/// Publishes nothing, so previews and tests never write to the shared container.
struct NoOpGlancePublisher: GlancePublishing {
  func publish() {}
  func clear() {}
}
