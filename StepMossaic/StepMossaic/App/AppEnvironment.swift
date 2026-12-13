import Foundation
import StepMossaicDomain
import SwiftData

/// Composition root: owns the app's long-lived collaborators and builds the
/// screen view models, so the SwiftUI tree never constructs HealthKit or SwiftData
/// dependencies itself.
///
/// Main-actor isolated because it wires up main-actor stores, the sync
/// coordinator, and view models. One `StepSource` is shared across screens so the
/// app drives a single HealthKit authorization flow rather than one per view
/// model, and the today view and the heatmap sync read the same source.
///
/// `@Observable` only so it can be injected through the SwiftUI environment; it
/// holds no observable state of its own.
@MainActor
@Observable
final class AppEnvironment {
  private let source: any StepSource
  private let stepLogStore: any StepLogStore
  private let marimoStore: any MarimoStore
  private let coordinator: StepSyncCoordinator
  private let calendar: Calendar
  private let now: @MainActor () -> Date
  /// The one scale every heatmap ranks with, shared with the coordinator so the
  /// levels it publishes outside the app match the ones Home draws.
  private let heatmapLevelScale: StepLevelScale

  /// The single cache-sync owner, shared across every cache-backed section so the
  /// app drives one sync rather than one per view model.
  let syncModel: StepSyncModel

  init(
    modelContainer: ModelContainer,
    calendar: Calendar = .current,
    // Overridable only so `#if DEBUG` UI-test scenarios can force a
    // deterministic, HealthKit-free `StepSource`; production call sites always
    // pass `nil` and get the real HealthKit-backed source.
    source: (any StepSource)? = nil,
    // Publishes nothing unless the production path asks for it, so previews and
    // UI-test scenarios never write to the App Group.
    makeGlancePublisher: (StepSyncCoordinator, Calendar) -> any GlancePublishing = { _, _ in
      NoOpGlancePublisher()
    }
  ) {
    let context = ModelContext(modelContainer)
    let source = source ?? HealthKitStepSource(calendar: calendar)
    let now: @MainActor () -> Date = { Date() }
    let stepLogStore = SwiftDataStepLogStore(context: context, calendar: calendar)
    let marimoStore = SwiftDataMarimoStore(context: context)
    // Marimo tuning is assembled here, in the composition root, rather than left as
    // a generator default — this is the seam a future Settings screen feeds a
    // persisted `sizeReferenceMonthlySteps` (the monthly-steps reference) into.
    let marimoConfig = MarimoGenerationConfig()
    let heatmapLevelScale = StepLevelScale()
    let coordinator = StepSyncCoordinator(
      source: source,
      stepLogStore: stepLogStore,
      marimoStore: marimoStore,
      calendar: calendar,
      now: now,
      marimoConfig: marimoConfig,
      heatmapLevelScale: heatmapLevelScale,
      freezePolicy: MarimoFreezePolicy(gracePeriodDays: 5)
    )

    self.source = source
    self.stepLogStore = stepLogStore
    self.marimoStore = marimoStore
    self.coordinator = coordinator
    self.calendar = calendar
    self.now = now
    self.heatmapLevelScale = heatmapLevelScale
    self.syncModel = StepSyncModel(
      coordinator: coordinator,
      glancePublisher: makeGlancePublisher(coordinator, calendar),
      reporter: DiagnosticsLogger.report
    )
  }

  /// Syncs after the app returns from the background, where neither an appearance
  /// nor a live tick is guaranteed, e.g. on a new day without steps yet.
  ///
  /// Does nothing until Health access is resolved: syncing before that always
  /// fails and would show as a load error.
  func syncAfterForegroundReturn() async {
    guard source.authorizationStatus() == .requested else { return }
    await syncModel.start()
  }

  /// Builds the Home today-steps view model bound to the shared step source.
  func makeHomeViewModel() -> HomeViewModel {
    HomeViewModel(source: source, calendar: calendar)
  }

  /// Builds the heatmap view model bound to the shared sync coordinator and cache.
  func makeHeatmapViewModel() -> HeatmapViewModel {
    HeatmapViewModel(
      coordinator: coordinator,
      stepLogStore: stepLogStore,
      calendar: calendar,
      levelScale: heatmapLevelScale,
      today: now
    )
  }

  /// Builds the growing-marimo view model bound to the shared sync coordinator.
  func makeGrowingMarimoViewModel() -> GrowingMarimoViewModel {
    GrowingMarimoViewModel(coordinator: coordinator)
  }

  /// Builds the shelf view model bound to the shared frozen-marimo store and the
  /// cache it reads each tapped month's heatmap detail from.
  func makeShelfViewModel() -> ShelfViewModel {
    ShelfViewModel(
      marimoStore: marimoStore,
      stepLogStore: stepLogStore,
      coordinator: coordinator,
      calendar: calendar,
      now: now,
      levelScale: heatmapLevelScale
    )
  }

  /// Builds the Settings view model bound to the shared step source (for Health
  /// status/connection) and the shared sync model (for triggering a rebuild).
  func makeSettingsViewModel() -> SettingsViewModel {
    SettingsViewModel(source: source, syncModel: syncModel)
  }
}
