import Foundation
import Observation
import StepMossaicDomain
import StepMossaicHeatmap

/// Drives the shelf: the frozen monthly marimos, newest month first.
///
/// Cache-render only — it does not own the sync. `StepSyncModel` owns the single
/// sync lifecycle (and the frozen-marimo reconciliation that runs as it settles);
/// this model mirrors that shared phase via `observe(_:)` and reads the persisted
/// snapshots, exactly like `HeatmapViewModel` and `GrowingMarimoViewModel`.
@MainActor
@Observable
final class ShelfViewModel {
  /// What the shelf should present.
  enum Phase: Equatable {
    /// Resolving the first load (or a quick differential sync). The shelf shows a
    /// redacted grid rather than the heatmap's import progress bar, since the
    /// monuments simply appear once they exist.
    case loading
    /// Frozen marimos to display, newest month first.
    case ready([FrozenMarimo])
    /// Sync settled but no month has been frozen yet (e.g. only the current,
    /// still-growing month has data).
    case empty
    /// The shared sync failed and there is no cache to render — distinct from
    /// `.empty`, which means sync succeeded and genuinely found nothing frozen.
    case failed
  }

  private(set) var phase: Phase = .loading
  /// Whether the most recently observed sync phase was `.failed`, so `reload()`
  /// can tell "no content because sync failed" apart from the ordinary
  /// "no content, sync is fine".
  private var lastSyncFailed = false

  private let marimoStore: any MarimoStore
  private let stepLogStore: any StepLogStore
  private let coordinator: StepSyncCoordinator
  private let calendar: Calendar
  private let now: @MainActor () -> Date
  private let levelScale: StepLevelScale

  init(
    marimoStore: any MarimoStore,
    stepLogStore: any StepLogStore,
    coordinator: StepSyncCoordinator,
    calendar: Calendar,
    now: @escaping @MainActor () -> Date,
    levelScale: StepLevelScale = StepLevelScale()
  ) {
    self.marimoStore = marimoStore
    self.stepLogStore = stepLogStore
    self.coordinator = coordinator
    self.calendar = calendar
    self.now = now
    self.levelScale = levelScale
  }

  /// The frozen marimos when ready, for the view and tests to read directly.
  var marimos: [FrozenMarimo] {
    if case .ready(let marimos) = phase { return marimos }
    return []
  }

  /// Mirrors the shared sync lifecycle into this section's own phase.
  ///
  /// - `.loading` / `.backfilling` both show the redacted grid: the shelf has no
  ///   per-section progress, so an in-flight backfill reads the same as a first
  ///   load.
  /// - `.ready` / `.empty` / `.failed` all reload the frozen snapshots from the
  ///   store; `reload()` then decides `.ready` vs `.empty` vs `.failed`, so a
  ///   `.failed` turn with frozen marimos still on hand still renders them.
  func observe(_ syncPhase: StepSyncModel.Phase) async {
    switch syncPhase {
    case .loading, .backfilling:
      phase = .loading
    case .ready, .empty:
      lastSyncFailed = false
      reload()
    case .failed:
      lastSyncFailed = true
      reload()
    }
  }

  /// Rebuilds the shelf from the persisted frozen marimos (no sync).
  ///
  /// `.ready` vs `.empty` is decided by the snapshots, not the sync phase: a
  /// settled-with-data cache whose only month is the current growing one has no
  /// frozen monument yet, so the shelf is still empty. Whether "no monuments"
  /// reads as that ordinary empty state or a failed one depends on whether this
  /// turn's sync actually succeeded — `lastSyncFailed` is how `observe(_:)`
  /// communicates that. A local read failure is always `.failed`.
  func reload() {
    do {
      // `allFrozen()` is chronological; reverse so the newest month leads the shelf.
      let marimos = Array(try marimoStore.allFrozen().reversed())
      phase = marimos.isEmpty ? (lastSyncFailed ? .failed : .empty) : .ready(marimos)
    } catch {
      phase = .failed
    }
  }

  /// Builds statistics and a heatmap for the selected month's frozen marimo.
  ///
  /// Reads the same cache and coverage as the Home heatmap. If the selected month's
  /// data cannot be read, returns `nil` so the sheet can still show the marimo.
  /// If only the preceding month's logs cannot be read, omits the comparison.
  func monthDetail(for yearMonth: YearMonth) -> MonthDetail? {
    do {
      let today = Day(containing: now(), calendar: calendar)
      let coverage = try coordinator.coverage()
      let interval = yearMonth.interval(calendar: calendar)
      let logs = try stepLogStore.logs(in: interval)
      let stepsByDay = Dictionary(uniqueKeysWithValues: logs.map { ($0.day, $0.steps) })
      let previousInterval = yearMonth.previous().interval(calendar: calendar)
      let previousLogs = (try? stepLogStore.logs(in: previousInterval)) ?? []
      let summary = MonthlyStepSummaryCalculator.summary(
        for: yearMonth,
        stepsByDay: stepsByDay,
        previousStepsByDay: Dictionary(
          uniqueKeysWithValues: previousLogs.map { ($0.day, $0.steps) }),
        coverage: coverage,
        today: today,
        calendar: calendar
      )
      let heatmap = StepHeatmapGenerator.heatmap(
        for: interval,
        stepsByDay: stepsByDay,
        coverage: coverage.clipped(through: today),
        calendar: calendar,
        levelScale: levelScale
      )
      return MonthDetail(
        weeks: HeatmapLayout.weeks(for: heatmap.cells, day: \.day, calendar: calendar),
        orderedWeekdaySymbols: calendar.orderedVeryShortWeekdaySymbols,
        positiveLevelCount: levelScale.positiveLevelCount,
        referenceColumnCount: HeatmapLayout.weekCount(for: interval, calendar: calendar),
        summary: summary,
        calendar: calendar
      )
    } catch {
      return nil
    }
  }
}

/// Statistics, calendar, and heatmap layout needed to render a single month.
struct MonthDetail: Sendable {
  let weeks: [HeatmapWeek<StepHeatmapCell>]
  let orderedWeekdaySymbols: [String]
  let positiveLevelCount: Int
  let referenceColumnCount: Int
  let summary: MonthlyStepSummary
  /// Supplies weekday names and localized dates in the same context as the heatmap.
  let calendar: Calendar
}
