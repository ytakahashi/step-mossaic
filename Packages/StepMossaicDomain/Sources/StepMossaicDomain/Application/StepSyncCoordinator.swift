import Foundation

/// Orchestrates syncing the daily-step cache from `StepSource` into `StepLogStore`
/// and reports the data `coverage` the rest of the app aggregates over.
///
/// Main-actor isolated because it drives a non-`Sendable` `StepLogStore`; the only
/// genuinely concurrent work is the `StepSource` reads, which are `async` and hop
/// off the main actor on their own. The store sees a single serialized caller.
///
/// Scope grows over later milestones (monthly marimo generation, month-rollover
/// regeneration, cache rebuild); for now it owns the backfill, differential sync,
/// and coverage construction.
@MainActor
public final class StepSyncCoordinator {
  /// Coarse classification of a `sync()` failure by which collaborator threw,
  /// so a caller can distinguish "HealthKit read failed" from "the local cache
  /// failed" without depending on either's concrete error type.
  ///
  /// Deliberately carries no underlying `Error`: keeping the case the only
  /// payload means there is nothing here a caller could accidentally log at a
  /// privacy-sensitive detail level.
  public enum Failure: Error, Equatable {
    /// A `StepSource` (HealthKit) call failed.
    case source
    /// A `StepLogStore` call failed.
    case persistence
  }

  private let source: any StepSource
  private let stepLogStore: any StepLogStore
  /// Persists the frozen monthly marimos the shelf renders. Non-`Sendable` and
  /// driven only from this main-actor coordinator, like `stepLogStore`.
  private let marimoStore: any MarimoStore
  private let calendar: Calendar
  /// Injected clock so "today" stays deterministic in tests instead of reading
  /// the wall clock.
  private let now: @MainActor () -> Date
  /// Backfill window size. The history is fetched one window at a time so progress
  /// can be reported and a long range never lands in a single HealthKit request.
  private let chunkSizeInDays: Int
  /// Tunables for marimo generation, injected like the calendar so the same
  /// instance drives both the heatmap's coverage and the growing marimo.
  private let marimoConfig: MarimoGenerationConfig
  /// Scale for the glance snapshot's levels. Separate from `marimoConfig`, whose
  /// scale tunes the marimo's color; pass the scale Home's heatmap uses so the
  /// two show the same levels.
  private let heatmapLevelScale: StepLevelScale
  /// Decides when a past month's marimo locks, injected so the grace window is a
  /// composition-root tuning value rather than a constant buried here.
  private let freezePolicy: MarimoFreezePolicy

  public init(
    source: any StepSource,
    stepLogStore: any StepLogStore,
    marimoStore: any MarimoStore,
    calendar: Calendar,
    now: @escaping @MainActor () -> Date,
    chunkSizeInDays: Int = 365,
    marimoConfig: MarimoGenerationConfig = MarimoGenerationConfig(),
    heatmapLevelScale: StepLevelScale = StepLevelScale(),
    freezePolicy: MarimoFreezePolicy = MarimoFreezePolicy(gracePeriodDays: 5)
  ) {
    precondition(chunkSizeInDays >= 1, "StepSyncCoordinator chunkSizeInDays must be >= 1")
    self.source = source
    self.stepLogStore = stepLogStore
    self.marimoStore = marimoStore
    self.calendar = calendar
    self.now = now
    self.chunkSizeInDays = chunkSizeInDays
    self.marimoConfig = marimoConfig
    self.heatmapLevelScale = heatmapLevelScale
    self.freezePolicy = freezePolicy
  }

  private var today: Day { Day(containing: now(), calendar: calendar) }

  /// Relays the source's live "today changed" tick so the sync owner can keep the
  /// cache fresh mid-session without itself depending on the `StepSource`.
  ///
  /// Each emission means today's samples may have changed, so the consumer should
  /// run a differential `sync()`; intermediate tick identities carry no
  /// information, so the cache is simply re-read from the source on each one.
  /// The `.bufferingNewest(1)` policy drops redundant ticks while the consumer is
  /// busy. A consumer that needs "one follow-up per burst" semantics should not
  /// read this stream ahead of its own sync work; `StepSyncModel` does that and
  /// also folds ticks that arrive while another sync request is already running.
  /// The underlying query is foreground-only and stops when the returned stream
  /// is cancelled.
  public func observeStepUpdates() -> AsyncStream<Void> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
      let task = Task { [source] in
        for await _ in source.observeTodayUpdates() {
          continuation.yield(())
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in
        task.cancel()
      }
    }
  }

  /// Brings the cache up to date, choosing the path from the stored anchor:
  /// the first run (no anchor) backfills the whole history. Later runs re-read
  /// from the earlier of the last synced day and the first day of the earliest
  /// unlocked month. `onProgress` runs on the main actor and ends with
  /// `.finished` on success.
  public func sync(onProgress: (SyncProgress) -> Void = { _ in }) async throws {
    // Pin the sync instant once per run so the queried interval end and the saved
    // anchor stay consistent even if the work straddles local midnight; reading
    // `now()` separately for each would record a different day than was fetched.
    let syncDate = now()
    let syncDay = Day(containing: syncDate, calendar: calendar)

    let anchor = try callPersistence { try stepLogStore.anchorState() }

    if let anchor {
      try await differentialSync(
        from: anchor, syncDate: syncDate, syncDay: syncDay, onProgress: onProgress)
    } else {
      try await backfill(syncDate: syncDate, syncDay: syncDay, onProgress: onProgress)
    }
    onProgress(.finished)
  }

  /// Builds the data coverage the domain aggregates over, from the persisted
  /// cache alone — no live source query.
  ///
  /// Rendering must survive HealthKit being momentarily unavailable or access not
  /// yet (re)resolved, so coverage is derived from what has been synced:
  /// - `firstAvailableDay` is the earliest cached day. Since 0-step days are not
  ///   stored, that is the user's first day with samples — the same day a live
  ///   earliest-sample query would report after a full backfill. Replacing a
  ///   range can move this boundary when the earliest samples change.
  /// - `lastSyncedDay` is how far sync has reached (the anchor), falling back to
  ///   today before the first sync so an empty interval is still valid.
  public func coverage() throws -> StepDataCoverage {
    try coverage(today: today)
  }

  /// Takes the caller's `today` so a render that pinned its instant does not read
  /// the clock a second time for the fallback.
  private func coverage(today: Day) throws -> StepDataCoverage {
    guard let anchor = try stepLogStore.anchorState() else {
      return StepDataCoverage(firstAvailableDay: nil, lastSyncedDay: today)
    }
    let lastSyncedDay = Day(containing: anchor.lastSyncedDate, calendar: calendar)
    let firstAvailableDay = try stepLogStore.earliestLoggedDay()

    // Keep the `firstAvailableDay <= lastSyncedDay` invariant even if a log
    // exists past the anchor (e.g. the clock moved backward).
    let clampedLast = firstAvailableDay.map { max($0, lastSyncedDay) } ?? lastSyncedDay
    return StepDataCoverage(firstAvailableDay: firstAvailableDay, lastSyncedDay: clampedLast)
  }

  /// The current month's growing marimo, computed on demand from the cached logs —
  /// no live source query and no persistence (this month is never frozen).
  ///
  /// Returns `nil` when the month has no available target day yet (e.g. the cache
  /// is empty, or coverage has not reached this month). `MarimoGenerator` drops
  /// future days and days before coverage on its own, so the marimo grows from the
  /// month start through today.
  public func growingMarimo() throws -> MarimoParameters? {
    // Pin the render instant once so the selected month and "today" cannot split
    // across local midnight while this read-only render is being assembled.
    let renderDate = now()
    let coverage = try coverage(today: Day(containing: renderDate, calendar: calendar))
    return try growingMarimo(at: renderDate, coverage: coverage)
  }

  /// The data shown outside the app, computed on demand from the cached logs — no
  /// live source query and no persistence.
  ///
  /// - Returns `nil` when no step data exists at all.
  /// - The marimo equals `growingMarimo()` at the same instant.
  /// - Levels use the range Home opens on, whatever range Home currently shows.
  public func glanceSnapshot() throws -> GlanceSnapshot? {
    // Pin the instant so the day, month, and update time cannot split across
    // local midnight.
    let renderDate = now()
    let today = Day(containing: renderDate, calendar: calendar)
    let coverage = try coverage(today: today)
    guard coverage.firstAvailableDay != nil else { return nil }

    let interval = GlanceSnapshotBuilder.requiredInterval(endingAt: today, calendar: calendar)
    let logs = try stepLogStore.logs(in: interval)

    return GlanceSnapshotBuilder.snapshot(
      at: renderDate,
      stepsByDay: Dictionary(logs.map { ($0.day, $0.steps) }, uniquingKeysWith: { $1 }),
      marimo: try growingMarimo(at: renderDate, coverage: coverage),
      coverage: coverage,
      calendar: calendar,
      levelScale: heatmapLevelScale
    )
  }

  private func growingMarimo(
    at renderDate: Date,
    coverage: StepDataCoverage
  ) throws -> MarimoParameters? {
    let month = YearMonth(date: renderDate, calendar: calendar)
    // Read only this month: the generator ranks each day against the earlier days
    // it is given, so passing a longer history would change the color.
    let logs = try stepLogStore.logs(in: month.interval(calendar: calendar))

    return MarimoGenerator.parameters(
      for: month,
      daily: logs,
      coverage: coverage,
      today: Day(containing: renderDate, calendar: calendar),
      calendar: calendar,
      config: marimoConfig
    )
  }

  /// Reconciles the persisted frozen marimos for every completed past month, from
  /// the first available month through last month. Idempotent, so it is safe to
  /// run after each sync:
  ///
  /// - A locked month is an immutable monument: it is skipped without re-reading
  ///   its logs, so a late HealthKit edit cannot alter it. Refreshing a locked
  ///   month is only possible through a full cache rebuild.
  /// - A grace-period month is regenerated every run, so late-arriving samples and
  ///   past corrections are absorbed until the grace window closes and it locks.
  /// - A month with no available day (e.g. entirely outside coverage) is skipped.
  ///
  /// The current month is never persisted here — it is the growing marimo, drawn
  /// on demand. Month rollover needs no separate detection: once a month ends it
  /// simply enters this past-month range on the next run.
  public func refreshFrozenMarimos() throws {
    // Pin the instant so the month boundary and lock decisions share one "now".
    let renderDate = now()
    let today = Day(containing: renderDate, calendar: calendar)
    let coverage = try coverage(today: today)
    guard let firstAvailableDay = coverage.firstAvailableDay else { return }

    let firstMonth = YearMonth(date: firstAvailableDay.start, calendar: calendar)
    let currentMonth = YearMonth(date: renderDate, calendar: calendar)
    // Nothing to freeze until at least one month has fully completed.
    guard firstMonth < currentMonth else { return }

    // Read existing snapshots once so a locked month is recognized and skipped
    // without a per-month store round trip.
    let lockedMonths = Set(try marimoStore.allFrozen().lazy.filter(\.isLocked).map(\.yearMonth))

    var month = firstMonth
    while month < currentMonth {
      defer { month = month.next() }
      guard !lockedMonths.contains(month) else { continue }

      let logs = try stepLogStore.logs(in: month.interval(calendar: calendar))
      guard
        let parameters = MarimoGenerator.parameters(
          for: month,
          daily: logs,
          coverage: coverage,
          today: today,
          calendar: calendar,
          config: marimoConfig
        )
      else { continue }

      // A past month is only ever `.grace` or `.locked`; `.growing` is reserved
      // for the current/future month, which this loop never reaches.
      let isLocked = freezePolicy.lockState(for: month, now: today, calendar: calendar) == .locked
      try marimoStore.save(
        FrozenMarimo(
          yearMonth: month, parameters: parameters, frozenAt: renderDate, isLocked: isLocked))
    }
  }

  /// Clears the persisted daily-step cache and every frozen marimo, including
  /// locked months, so a full rebuild can start clean.
  ///
  /// HealthKit itself is never touched — this only wipes the SwiftData caches
  /// derived from it. Re-populating the cleared stores is the caller's job: with
  /// the anchor gone, the next `sync()` takes the same full-backfill path as a
  /// first launch, and `refreshFrozenMarimos()` regenerates every past month from
  /// scratch once that backfill lands.
  public func rebuildCache() throws {
    try stepLogStore.reset()
    try marimoStore.reset()
  }

  private func backfill(
    syncDate: Date,
    syncDay: Day,
    onProgress: (SyncProgress) -> Void
  ) async throws {
    guard let earliest = try await callSource({ try await source.earliestSampleDate() }) else {
      // No samples yet: leave the anchor unset so a later launch retries the full
      // backfill once data exists (e.g. the user starts accruing steps, or a
      // device restore imports history) instead of locking into differential sync
      // from today and missing everything before it.
      return
    }

    let fullInterval = DayInterval(
      start: Day(containing: earliest, calendar: calendar),
      end: syncDay
    )
    let totalDays = fullInterval.days(calendar: calendar).count
    var completedDays = 0
    onProgress(.backfilling(completedDays: completedDays, totalDays: totalDays))

    for chunk in fullInterval.chunked(maxDays: chunkSizeInDays, calendar: calendar) {
      let daily = try await callSource({ try await source.dailySteps(in: chunk) })
      try callPersistence { try stepLogStore.upsert(daily) }
      completedDays += chunk.days(calendar: calendar).count
      onProgress(.backfilling(completedDays: completedDays, totalDays: totalDays))
    }

    try callPersistence { try stepLogStore.saveAnchor(SyncAnchor(lastSyncedDate: syncDate)) }
  }

  private func differentialSync(
    from anchor: SyncAnchor,
    syncDate: Date,
    syncDay: Day,
    onProgress: (SyncProgress) -> Void
  ) async throws {
    onProgress(.syncing)

    let lastSynced = Day(containing: anchor.lastSyncedDate, calendar: calendar)
    // Re-read every day that can still affect a grace-period marimo. Locked
    // months outside the catch-up window require a full cache rebuild.
    let earliestUnlocked = freezePolicy.earliestUnlockedMonth(now: syncDay, calendar: calendar)
    let unlockedStart = earliestUnlocked.interval(calendar: calendar).start
    // The month start also bounds the range when the anchor is in the future.
    let interval = DayInterval(start: min(lastSynced, unlockedStart), end: syncDay)
    let daily = try await callSource({ try await source.dailySteps(in: interval) })
    // HealthKit also returns no data when read access is denied. An empty
    // result cannot establish that the cached samples were deleted.
    if !daily.isEmpty {
      try callPersistence { try stepLogStore.replaceLogs(in: interval, with: daily) }
    }

    try callPersistence { try stepLogStore.saveAnchor(SyncAnchor(lastSyncedDate: syncDate)) }
  }

  /// Runs a `StepSource` call and reclassifies any failure as `Failure.source`,
  /// so `StepSyncModel` can distinguish it from a persistence failure without
  /// knowing `StepSource`'s concrete error type.
  private func callSource<T>(_ work: () async throws -> T) async throws -> T {
    do {
      return try await work()
    } catch {
      throw Failure.source
    }
  }

  /// Runs a `StepLogStore` call and reclassifies any failure as
  /// `Failure.persistence`, for the same reason as `callSource(_:)`.
  private func callPersistence<T>(_ work: () throws -> T) throws -> T {
    do {
      return try work()
    } catch {
      throw Failure.persistence
    }
  }
}
