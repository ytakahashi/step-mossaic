import Foundation

extension GlanceStore {
  public enum AppGroupError: Error, Equatable {
    /// The process is not entitled to the App Group.
    case containerUnavailable
  }

  /// Must match the App Groups entitlement of every target that calls `appGroup()`.
  private static let appGroupIdentifier = "group.net.ytakahashi.StepMossaic"

  /// The store shared by the app and its extensions.
  public static func appGroup() throws -> GlanceStore {
    guard
      let container = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    else { throw AppGroupError.containerUnavailable }
    return GlanceStore(
      directory: container.appending(path: "Glance", directoryHint: .isDirectory))
  }
}
