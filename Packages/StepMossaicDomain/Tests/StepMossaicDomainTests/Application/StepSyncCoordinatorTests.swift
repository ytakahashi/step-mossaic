import Foundation
import Testing

@testable import StepMossaicDomain

private let calendar = TestCalendar.utc

/// A precise UTC instant, for exercising the local-midnight boundary.
private func instant(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
  calendar.date(
    from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// A clock that hands out each instant in `times` on successive reads (pinning to
/// the last once exhausted) and counts how many times it was read, so a test can
/// detect whether the coordinator reads `now()` more than once per sync.
@MainActor
private final class TickingClock {
  private let times: [Date]
  private(set) var reads = 0

  init(_ times: [Date]) { self.times = times }

  func now() -> Date {
    defer { reads += 1 }
    return times[min(reads, times.count - 1)]
  }
}

@MainActor
private func makeCoordinator(
  source: FakeStepSource,
  store: FakeStepLogStore,
  today: Date,
  chunkSizeInDays: Int = 365,
  marimoStore: FakeMarimoStore = FakeMarimoStore(),
  freezePolicy: MarimoFreezePolicy = MarimoFreezePolicy(gracePeriodDays: 5)
) -> StepSyncCoordinator {
  StepSyncCoordinator(
    source: source,
    stepLogStore: store,
    marimoStore: marimoStore,
    calendar: calendar,
    now: { today },
    chunkSizeInDays: chunkSizeInDays,
    freezePolicy: freezePolicy
  )
}

@MainActor
@Test("First sync backfills from the earliest sample to today in chunks")
func firstSyncBackfillsWholeHistoryInChunks() async throws {
  // Arrange: 41 days of history (Jan 1 .. Feb 10), fetched 10 days at a time.
  let source = FakeStepSource(
    earliest: makeDate(2026, 1, 1),
    stepsByDay: [makeDay(2026, 1, 5): 5_000, makeDay(2026, 2, 10): 8_000]
  )
  let store = FakeStepLogStore()
  let coordinator = makeCoordinator(
    source: source, store: store, today: makeDate(2026, 2, 10), chunkSizeInDays: 10
  )

  // Act
  try await coordinator.sync()

  // Assert: measured days are cached, and the range was fetched as 5 chunks
  // (ceil(41 / 10)) rather than one large request.
  #expect(source.requestedIntervals.count == 5)
  #expect(store.upsertCallCount == 5)
  #expect(
    try store.logs(in: DayInterval(start: makeDay(2026, 1, 1), end: makeDay(2026, 2, 10))).count
      == 2)
  // The anchor advances to today so the next run takes the differential path.
  #expect(try store.anchorState()?.lastSyncedDate == makeDate(2026, 2, 10))
}

@MainActor
@Test("Backfill reports day-based progress reaching completion")
func backfillReportsProgressToCompletion() async throws {
  // Arrange
  let source = FakeStepSource(earliest: makeDate(2026, 1, 1))
  let coordinator = makeCoordinator(
    source: source, store: FakeStepLogStore(), today: makeDate(2026, 1, 10), chunkSizeInDays: 4
  )
  var events: [SyncProgress] = []

  // Act
  try await coordinator.sync { events.append($0) }

  // Assert: progress is denominated in days (10), advances, and ends finished.
  #expect(events.first == .backfilling(completedDays: 0, totalDays: 10))
  #expect(events.contains(.backfilling(completedDays: 10, totalDays: 10)))
  #expect(events.last == .finished)
}

@MainActor
@Test("Backfill is skipped and no anchor saved when there are no samples")
func backfillSkippedWhenNoSamples() async throws {
  // Arrange: HealthKit has no step samples yet.
  let source = FakeStepSource(earliest: nil)
  let store = FakeStepLogStore()
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 2, 10))

  // Act
  try await coordinator.sync()

  // Assert: leaving the anchor unset lets a later launch retry the full backfill
  // once data exists, rather than locking into differential sync from today.
  #expect(source.requestedIntervals.isEmpty)
  #expect(try store.anchorState() == nil)
}

@MainActor
@Test("Differential sync starts at the anchor when it predates the unlocked month")
func differentialSyncCatchesUpFromEarlierAnchor() async throws {
  // Arrange: January has locked, but the anchor precedes February.
  let source = FakeStepSource(
    earliest: makeDate(2026, 1, 1),
    stepsByDay: [makeDay(2026, 2, 9): 6_000]
  )
  let store = FakeStepLogStore(anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 1, 31)))
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 2, 10))

  // Act
  try await coordinator.sync()

  // Assert
  #expect(
    source.requestedIntervals == [
      DayInterval(start: makeDay(2026, 1, 31), end: makeDay(2026, 2, 10))
    ])
  #expect(try store.anchorState()?.lastSyncedDate == makeDate(2026, 2, 10))
}

@MainActor
@Test("Differential sync removes the cached day when its samples are deleted")
func differentialSyncRemovesOmittedDay() async throws {
  // Arrange
  let deletedDay = makeDay(2026, 6, 7)
  let remainingDay = makeDay(2026, 6, 15)
  let remaining = DailySteps(day: remainingDay, steps: 3_000)
  let source = FakeStepSource(stepsByDay: [remainingDay: remaining.steps])
  let store = FakeStepLogStore(
    seedLogs: [DailySteps(day: deletedDay, steps: 6_000), remaining],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 20))
  )
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 6, 21))

  // Act
  try await coordinator.sync()

  // Assert
  let june = YearMonth(year: 2026, month: 6).interval(calendar: calendar)
  #expect(try store.logs(in: june) == [remaining])
  #expect(try coordinator.coverage().firstAvailableDay == remainingDay)
}

@MainActor
@Test("Differential sync keeps its range valid when the anchor is in the future")
func differentialSyncHandlesClockRollback() async throws {
  // Arrange
  let source = FakeStepSource()
  let store = FakeStepLogStore(anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 7, 2)))
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 6, 30))

  // Act
  try await coordinator.sync()

  // Assert
  #expect(
    source.requestedIntervals == [
      DayInterval(start: makeDay(2026, 6, 1), end: makeDay(2026, 6, 30))
    ])
  #expect(try store.anchorState()?.lastSyncedDate == makeDate(2026, 6, 30))
}

@MainActor
@Test("Coverage maps the earliest cached day and anchor to the data range")
func coverageMapsCacheAndAnchor() throws {
  // Arrange: a cache holding logs back to Jan 1, synced through Feb 10.
  let store = FakeStepLogStore(
    seedLogs: [DailySteps(day: makeDay(2026, 1, 1), steps: 5_000)],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 2, 10))
  )
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 2, 28))

  // Act: no live source query is made; coverage comes from the cache.
  let coverage = try coordinator.coverage()

  // Assert: first available day is the earliest cached day, last synced day comes
  // from the anchor (not today).
  #expect(coverage.firstAvailableDay == makeDay(2026, 1, 1))
  #expect(coverage.lastSyncedDay == makeDay(2026, 2, 10))
}

@MainActor
@Test("Coverage has no first available day when the cache is empty")
func coverageEmptyWhenCacheEmpty() throws {
  // Arrange: nothing synced or stored yet.
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: FakeStepLogStore(), today: makeDate(2026, 2, 10)
  )

  // Act
  let coverage = try coordinator.coverage()

  // Assert: no coverage; last synced day falls back to today before any sync.
  #expect(coverage.firstAvailableDay == nil)
  #expect(coverage.lastSyncedDay == makeDay(2026, 2, 10))
}

@MainActor
@Test("Backfill crossing midnight pins the fetched range end and anchor to one day")
func backfillPinsClockAcrossMidnight() async throws {
  // Arrange: a clock that rolls to the next day on its second read. If the
  // coordinator read it twice — once for the range end, once for the anchor — the
  // run straddling midnight would record Feb 11 for one and Feb 10 for the other.
  let clock = TickingClock([instant(2026, 2, 10, 23, 59), instant(2026, 2, 11, 0, 0)])
  let source = FakeStepSource(earliest: makeDate(2026, 1, 1))
  let store = FakeStepLogStore()
  let coordinator = StepSyncCoordinator(
    source: source, stepLogStore: store, marimoStore: FakeMarimoStore(), calendar: calendar,
    now: clock.now)

  // Act
  try await coordinator.sync()

  // Assert: the clock is read exactly once, so the fetched range end and the saved
  // anchor agree on Feb 10 despite the midnight crossing.
  #expect(clock.reads == 1)
  #expect(source.requestedIntervals.last?.end == makeDay(2026, 2, 10))
  #expect(try store.anchorState()?.lastSyncedDate == instant(2026, 2, 10, 23, 59))
}

@MainActor
@Test("Differential sync crossing midnight pins the fetched range end and anchor to one day")
func differentialSyncPinsClockAcrossMidnight() async throws {
  // Arrange: already synced through Feb 1; the clock rolls past midnight mid-run.
  let clock = TickingClock([instant(2026, 2, 10, 23, 59), instant(2026, 2, 11, 0, 0)])
  let source = FakeStepSource(earliest: makeDate(2026, 1, 1))
  let store = FakeStepLogStore(anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 2, 1)))
  let coordinator = StepSyncCoordinator(
    source: source, stepLogStore: store, marimoStore: FakeMarimoStore(), calendar: calendar,
    now: clock.now)

  // Act
  try await coordinator.sync()

  // Assert: a single clock read keeps the window end and the anchor on Feb 10.
  #expect(clock.reads == 1)
  #expect(
    source.requestedIntervals == [
      DayInterval(start: makeDay(2026, 2, 1), end: makeDay(2026, 2, 10))
    ])
  #expect(try store.anchorState()?.lastSyncedDate == instant(2026, 2, 10, 23, 59))
}

// MARK: - Growing marimo

@MainActor
@Test("The growing marimo aggregates the current month's cached days up to today")
func growingMarimoAggregatesThisMonth() throws {
  // Arrange: June 1 and June 10 measured, synced through today (June 15).
  let store = FakeStepLogStore(
    seedLogs: [
      DailySteps(day: makeDay(2026, 6, 1), steps: 6_000),
      DailySteps(day: makeDay(2026, 6, 10), steps: 9_000),
    ],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 15))
  )
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 6, 15))

  // Act
  let marimo = try coordinator.growingMarimo()

  // Assert: the month's total drives the marimo and the size is past the floor.
  let parameters = try #require(marimo)
  #expect(parameters.totalSteps == 15_000)
  #expect(parameters.sizeUnit > 0)
}

@MainActor
@Test("The growing marimo is nil when no step data has ever existed")
func growingMarimoNilWithoutData() throws {
  // Arrange: an empty cache has no coverage, so the month has no available day.
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: FakeStepLogStore(), today: makeDate(2026, 6, 15))

  // Act & Assert
  #expect(try coordinator.growingMarimo() == nil)
}

@MainActor
@Test("The growing marimo excludes days after today within the month")
func growingMarimoExcludesFutureDays() throws {
  // Arrange: a stray log dated past the sync anchor (June 20) must not count while
  // today is June 15.
  let store = FakeStepLogStore(
    seedLogs: [
      DailySteps(day: makeDay(2026, 6, 1), steps: 6_000),
      DailySteps(day: makeDay(2026, 6, 20), steps: 9_999),
    ],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 15))
  )
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 6, 15))

  // Act
  let parameters = try #require(try coordinator.growingMarimo())

  // Assert: only the in-range day counts; the future day is outside coverage.
  #expect(parameters.totalSteps == 6_000)
}

@MainActor
@Test("The growing marimo pins the rendered month and today to one clock read")
func growingMarimoPinsClockAcrossMonthBoundary() throws {
  // Arrange: the clock moves from June to July after the render instant is read.
  // Reading month and today separately would make the generator inputs describe
  // two different render instants.
  let clock = TickingClock([instant(2026, 6, 30, 23, 59), instant(2026, 7, 1, 0, 0)])
  let store = FakeStepLogStore(
    seedLogs: [
      DailySteps(day: makeDay(2026, 6, 1), steps: 6_000),
      DailySteps(day: makeDay(2026, 6, 30), steps: 9_999),
      DailySteps(day: makeDay(2026, 7, 1), steps: 7_777),
    ],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 7, 1))
  )
  let coordinator = StepSyncCoordinator(
    source: FakeStepSource(), stepLogStore: store, marimoStore: FakeMarimoStore(),
    calendar: calendar, now: clock.now)

  // Act
  let parameters = try #require(try coordinator.growingMarimo())

  // Assert: the June render uses June 30 as today, not the next clock tick.
  #expect(clock.reads == 1)
  #expect(parameters.totalSteps == 15_999)
}

// MARK: - Glance snapshot

@MainActor
@Test("The glance snapshot carries the same marimo as the growing marimo")
func glanceSnapshotMatchesGrowingMarimo() throws {
  // Arrange: a full May of varied steps gives June enough history to be ranked, so
  // the color would differ if May's logs reached the marimo generator.
  let may = YearMonth(year: 2026, month: 5).interval(calendar: calendar).days(calendar: calendar)
  let june = (1...15).map { DailySteps(day: makeDay(2026, 6, $0), steps: 9_000 + $0 * 100) }
  let logs = may.enumerated().map { DailySteps(day: $1, steps: 2_000 + $0 * 100) } + june
  let store = FakeStepLogStore(
    seedLogs: logs, anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 15)))
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 6, 15))

  // Act
  let snapshot = try #require(try coordinator.glanceSnapshot())

  // Assert
  let growing = try #require(try coordinator.growingMarimo())
  #expect(snapshot.marimo == growing)
  #expect(snapshot.todaySteps == 10_500)
  // Guards the fixture: the longer history must actually change the color.
  let withMay = MarimoGenerator.parameters(
    for: YearMonth(year: 2026, month: 6), daily: logs, coverage: try coordinator.coverage(),
    today: makeDay(2026, 6, 15), calendar: calendar, config: MarimoGenerationConfig())
  #expect(withMay?.colorLevel != growing.colorLevel)
}

@MainActor
@Test("The glance snapshot pins its day, month, and update time to one clock read")
func glanceSnapshotPinsClockAcrossMonthBoundary() throws {
  // Arrange: the clock crosses into July right after the first read.
  let beforeMidnight = instant(2026, 6, 30, 23, 59)
  let clock = TickingClock([beforeMidnight, instant(2026, 7, 1, 0, 0)])
  let store = FakeStepLogStore(
    seedLogs: [
      DailySteps(day: makeDay(2026, 6, 30), steps: 9_999),
      DailySteps(day: makeDay(2026, 7, 1), steps: 7_777),
    ],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 7, 1))
  )
  let coordinator = StepSyncCoordinator(
    source: FakeStepSource(), stepLogStore: store, marimoStore: FakeMarimoStore(),
    calendar: calendar, now: clock.now)

  // Act
  let snapshot = try #require(try coordinator.glanceSnapshot())

  // Assert
  #expect(clock.reads == 1)
  #expect(snapshot.updatedAt == beforeMidnight)
  #expect(snapshot.day == makeDay(2026, 6, 30))
  #expect(snapshot.month == YearMonth(year: 2026, month: 6))
  #expect(snapshot.todaySteps == 9_999)
  #expect(snapshot.marimo?.totalSteps == 9_999)
}

@MainActor
@Test("The glance snapshot is nil when no step data has ever existed")
func glanceSnapshotNilWithoutData() throws {
  // Arrange
  let clock = TickingClock([makeDate(2026, 6, 15)])
  let coordinator = StepSyncCoordinator(
    source: FakeStepSource(), stepLogStore: FakeStepLogStore(), marimoStore: FakeMarimoStore(),
    calendar: calendar, now: clock.now)

  // Act
  let snapshot = try coordinator.glanceSnapshot()

  // Assert
  #expect(snapshot == nil)
  // Without an anchor, coverage falls back to today; that must reuse the pinned instant.
  #expect(clock.reads == 1)
}

@MainActor
@Test("Glance levels rank on the heatmap scale, not the marimo's")
func glanceSnapshotUsesHeatmapLevelScale() throws {
  // Arrange: eight distinct days fill every level of either scale.
  let logs = (1...8).map { DailySteps(day: makeDay(2026, 6, $0), steps: $0 * 1_000) }
  let store = FakeStepLogStore(
    seedLogs: logs, anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 8)))
  let coordinator = StepSyncCoordinator(
    source: FakeStepSource(), stepLogStore: store, marimoStore: FakeMarimoStore(),
    calendar: calendar, now: { makeDate(2026, 6, 8) },
    marimoConfig: MarimoGenerationConfig(levelScale: StepLevelScale(positiveLevelCount: 2)),
    heatmapLevelScale: StepLevelScale(positiveLevelCount: 6))

  // Act
  let snapshot = try #require(try coordinator.glanceSnapshot())

  // Assert
  #expect(snapshot.recentDays.compactMap(\.level).max() == StepLevel(rawValue: 6))
  #expect(snapshot.levelScale.positiveLevelCount == 6)
}

// MARK: - Frozen marimos

@MainActor
@Test("Reconciling freezes every completed past month but never the current month")
func refreshFreezesPastMonthsNotCurrent() throws {
  // Arrange: April .. June measured, synced through today (June 15).
  let store = FakeStepLogStore(
    seedLogs: [
      DailySteps(day: makeDay(2026, 4, 5), steps: 5_000),
      DailySteps(day: makeDay(2026, 5, 10), steps: 6_000),
      DailySteps(day: makeDay(2026, 6, 3), steps: 7_000),
    ],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 15))
  )
  let marimoStore = FakeMarimoStore()
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 6, 15), marimoStore: marimoStore)

  // Act
  try coordinator.refreshFrozenMarimos()

  // Assert: April and May are frozen; June is the growing month and not persisted.
  #expect(
    try marimoStore.allFrozen().map(\.yearMonth) == [
      YearMonth(year: 2026, month: 4),
      YearMonth(year: 2026, month: 5),
    ])
  // April's total is its one logged day; the other available April days are 0.
  #expect(try marimoStore.frozenMarimo(for: YearMonth(year: 2026, month: 4))?.totalSteps == 5_000)
  #expect(try marimoStore.frozenMarimo(for: YearMonth(year: 2026, month: 6)) == nil)
}

@MainActor
@Test("Differential sync brings late samples into the grace-period marimo")
func differentialSyncRegeneratesGraceMonthWithLateSamples() async throws {
  // Arrange
  let may = YearMonth(year: 2026, month: 5)
  let existingDay = makeDay(2026, 5, 10)
  let lateDay = makeDay(2026, 5, 20)
  let store = FakeStepLogStore(
    seedLogs: [DailySteps(day: existingDay, steps: 6_000)],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 2))
  )
  let source = FakeStepSource(stepsByDay: [existingDay: 6_000, lateDay: 3_000])
  let marimoStore = FakeMarimoStore()
  let coordinator = makeCoordinator(
    source: source, store: store, today: makeDate(2026, 6, 3), marimoStore: marimoStore)
  try coordinator.refreshFrozenMarimos()
  let before = try #require(try marimoStore.frozenMarimo(for: may))

  // Act
  try await coordinator.sync()
  try coordinator.refreshFrozenMarimos()

  // Assert
  let after = try #require(try marimoStore.frozenMarimo(for: may))
  #expect(before.isLocked == false)
  #expect(before.totalSteps == 6_000)
  #expect(after.isLocked == false)
  #expect(after.totalSteps == 9_000)
  #expect(
    source.requestedIntervals == [
      DayInterval(start: makeDay(2026, 5, 1), end: makeDay(2026, 6, 3))
    ])
}

@MainActor
@Test("An empty differential result preserves cached steps and the grace-period marimo")
func differentialSyncPreservesCacheWhenSourceReturnsNoData() async throws {
  // Arrange
  let may = YearMonth(year: 2026, month: 5)
  let today = makeDate(2026, 6, 3)
  let cached = [
    DailySteps(day: makeDay(2026, 5, 10), steps: 6_000),
    DailySteps(day: makeDay(2026, 6, 2), steps: 3_000),
  ]
  let store = FakeStepLogStore(
    seedLogs: cached, anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 2)))
  let source = FakeStepSource()
  let marimoStore = FakeMarimoStore()
  let coordinator = makeCoordinator(
    source: source, store: store, today: today, marimoStore: marimoStore)
  try coordinator.refreshFrozenMarimos()
  let graceMarimo = try #require(try marimoStore.frozenMarimo(for: may))

  // Act
  try await coordinator.sync()
  try coordinator.refreshFrozenMarimos()

  // Assert
  let interval = DayInterval(start: makeDay(2026, 5, 1), end: makeDay(2026, 6, 3))
  #expect(source.requestedIntervals == [interval])
  #expect(try store.logs(in: interval) == cached)
  #expect(try store.anchorState()?.lastSyncedDate == today)
  #expect(graceMarimo.isLocked == false)
  #expect(try marimoStore.frozenMarimo(for: may) == graceMarimo)
}

@MainActor
@Test("Differential sync skips the previous month once its grace period ends")
func differentialSyncSkipsPreviousMonthAfterGrace() async throws {
  // Arrange
  let may = YearMonth(year: 2026, month: 5)
  let mayDay = makeDay(2026, 5, 10)
  let cachedMay = DailySteps(day: mayDay, steps: 6_000)
  let store = FakeStepLogStore(
    seedLogs: [cachedMay], anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 5)))
  let source = FakeStepSource(stepsByDay: [mayDay: 9_000])
  let marimoStore = FakeMarimoStore()
  let coordinator = makeCoordinator(
    source: source, store: store, today: makeDate(2026, 6, 6), marimoStore: marimoStore)
  try coordinator.refreshFrozenMarimos()
  let locked = try #require(try marimoStore.frozenMarimo(for: may))

  // Act
  try await coordinator.sync()
  try coordinator.refreshFrozenMarimos()

  // Assert
  #expect(
    source.requestedIntervals == [
      DayInterval(start: makeDay(2026, 6, 1), end: makeDay(2026, 6, 6))
    ])
  #expect(try store.logs(in: may.interval(calendar: calendar)) == [cachedMay])
  #expect(locked.isLocked)
  #expect(try marimoStore.frozenMarimo(for: may) == locked)
}

@MainActor
@Test("A locked month is left untouched even when its underlying logs change")
func refreshSkipsLockedMonth() throws {
  // Arrange: April is already locked in the store from an earlier snapshot, while
  // the cached April logs now say something different.
  let store = FakeStepLogStore(
    seedLogs: [DailySteps(day: makeDay(2026, 4, 5), steps: 9_999)],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 5, 20))
  )
  let lockedApril = FrozenMarimo(
    yearMonth: YearMonth(year: 2026, month: 4),
    sizeUnit: 0.5, colorLevel: 2, bumpiness: 0.3, seed: 1,
    totalSteps: 1_111, frozenAt: makeDate(2026, 5, 1), isLocked: true
  )
  let marimoStore = FakeMarimoStore(seed: [lockedApril])
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 5, 20), marimoStore: marimoStore)

  // Act
  try coordinator.refreshFrozenMarimos()

  // Assert: the locked monument keeps its baked total and is never re-saved.
  #expect(try marimoStore.frozenMarimo(for: YearMonth(year: 2026, month: 4))?.totalSteps == 1_111)
  #expect(marimoStore.saveCallCount == 0)
}

// MARK: - Cache rebuild

@MainActor
@Test("Rebuilding the cache clears both the daily logs and the frozen marimos")
func rebuildCacheClearsBothStores() throws {
  // Arrange: a populated cache with a synced anchor and one frozen past month.
  let store = FakeStepLogStore(
    seedLogs: [
      DailySteps(day: makeDay(2026, 4, 5), steps: 5_000),
      DailySteps(day: makeDay(2026, 5, 10), steps: 6_000),
    ],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 15))
  )
  let marimoStore = FakeMarimoStore()
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 6, 15), marimoStore: marimoStore)
  try coordinator.refreshFrozenMarimos()
  #expect(try marimoStore.allFrozen().isEmpty == false)

  // Act
  try coordinator.rebuildCache()

  // Assert: both stores are empty, including the anchor, so the next sync takes
  // the full-backfill path again.
  #expect(
    try store.logs(in: DayInterval(start: makeDay(2026, 1, 1), end: makeDay(2026, 12, 31))).isEmpty)
  #expect(try store.anchorState() == nil)
  #expect(try marimoStore.allFrozen().isEmpty)
}

@MainActor
@Test("A past month entirely outside coverage is skipped, not frozen empty")
func refreshSkipsMonthWithoutAvailableDays() throws {
  // Arrange: data exists only for January (synced through Jan 31), but today is in
  // April, so February and March are past months with no available day.
  let store = FakeStepLogStore(
    seedLogs: [DailySteps(day: makeDay(2026, 1, 5), steps: 5_000)],
    anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 1, 31))
  )
  let marimoStore = FakeMarimoStore()
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 4, 15), marimoStore: marimoStore)

  // Act
  try coordinator.refreshFrozenMarimos()

  // Assert: only January, which has covered days, is frozen.
  #expect(try marimoStore.allFrozen().map(\.yearMonth) == [YearMonth(year: 2026, month: 1)])
}

private struct TestError: Error {}

@MainActor
@Test("A first sync backfill classifies a source failure as .source")
func backfillSourceFailureClassifiesAsSource() async throws {
  // Arrange: no anchor yet, so `sync()` takes the backfill path, and the source
  // fails on its first call (`earliestSampleDate()`).
  let source = FakeStepSource()
  source.errorToThrow = TestError()
  let store = FakeStepLogStore()
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 6, 28))

  // Act & Assert
  await #expect(throws: StepSyncCoordinator.Failure.source) {
    try await coordinator.sync()
  }
}

@MainActor
@Test("A first sync backfill classifies an upsert failure as .persistence")
func backfillPersistenceFailureClassifiesAsPersistence() async throws {
  // Arrange: the source succeeds, but the store fails once samples are ready to
  // be written back.
  let source = FakeStepSource(
    earliest: makeDate(2026, 6, 1), stepsByDay: [makeDay(2026, 6, 27): 8_432])
  let store = FakeStepLogStore()
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 6, 28))
  store.errorToThrow = TestError()

  // Act & Assert
  await #expect(throws: StepSyncCoordinator.Failure.persistence) {
    try await coordinator.sync()
  }
}

@MainActor
@Test("A differential sync classifies a source failure as .source")
func differentialSourceFailureClassifiesAsSource() async throws {
  // Arrange: an existing anchor takes the differential path, which reads the
  // source before ever touching the store.
  let store = FakeStepLogStore(anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 20)))
  let source = FakeStepSource()
  source.errorToThrow = TestError()
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 6, 28))

  // Act & Assert
  await #expect(throws: StepSyncCoordinator.Failure.source) {
    try await coordinator.sync()
  }
}

@MainActor
@Test("A differential sync classifies a saveAnchor failure as .persistence")
func differentialPersistenceFailureClassifiesAsPersistence() async throws {
  // Arrange: the source succeeds, but the store fails on the final anchor save.
  let store = FakeStepLogStore(anchor: SyncAnchor(lastSyncedDate: makeDate(2026, 6, 20)))
  let source = FakeStepSource(stepsByDay: [makeDay(2026, 6, 27): 8_432])
  let coordinator = makeCoordinator(source: source, store: store, today: makeDate(2026, 6, 28))
  store.errorToThrow = TestError()

  // Act & Assert
  await #expect(throws: StepSyncCoordinator.Failure.persistence) {
    try await coordinator.sync()
  }
}

@MainActor
@Test("Reading the stored anchor before a sync classifies as .persistence")
func anchorReadFailureClassifiesAsPersistence() async throws {
  // Arrange: `anchorState()` itself fails, before either path is chosen.
  let store = FakeStepLogStore()
  store.errorToThrow = TestError()
  let coordinator = makeCoordinator(
    source: FakeStepSource(), store: store, today: makeDate(2026, 6, 28))

  // Act & Assert
  await #expect(throws: StepSyncCoordinator.Failure.persistence) {
    try await coordinator.sync()
  }
}
