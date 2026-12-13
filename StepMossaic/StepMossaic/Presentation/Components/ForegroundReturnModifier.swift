import SwiftUI

extension View {
  /// Runs `action` each time the app comes back from the background.
  ///
  /// Not run on launch, where the screens already load by themselves, nor after a
  /// brief interruption such as Control Center.
  func onForegroundReturn(perform action: @escaping () async -> Void) -> some View {
    modifier(ForegroundReturnModifier(action: action))
  }
}

/// Reads `scenePhase` here rather than in the modified view, whose body would
/// otherwise be re-evaluated on every phase change.
private struct ForegroundReturnModifier: ViewModifier {
  @Environment(\.scenePhase) private var scenePhase
  @State private var wasInBackground = false
  let action: () async -> Void

  func body(content: Content) -> some View {
    content.onChange(of: scenePhase) { _, newPhase in
      switch newPhase {
      case .background:
        wasInBackground = true
      case .active where wasInBackground:
        wasInBackground = false
        Task { await action() }
      default:
        // The way back passes through `.inactive`, so keep the flag until `.active`.
        break
      }
    }
  }
}
