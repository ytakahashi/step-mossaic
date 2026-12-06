#if DEBUG
  import Foundation
  import StepMossaicDomain
  import SwiftData

  /// Supplies the same step history to the UI-test cache and source, so the
  /// `withData` scenario retains its sample history when sync re-reads it.
  enum UITestFixtures {
    /// Builds two full prior months and the current month through today.
    static func sampleData(now: Date, calendar: Calendar) -> [DailySteps] {
      let today = Day(containing: now, calendar: calendar)
      let thisMonth = YearMonth(date: now, calendar: calendar)
      let start = thisMonth.previous().previous().interval(calendar: calendar).start
      return DayInterval(start: start, end: today).days(calendar: calendar).map { day in
        // Vary the step counts so the heatmap and marimo have visible texture.
        let dayOfMonth = calendar.component(.day, from: day.start)
        return DailySteps(day: day, steps: 3000 + (dayOfMonth * 431) % 6000)
      }
    }

    /// Seeds the in-memory store with an anchor so startup exercises differential sync.
    static func seed(_ days: [DailySteps], anchor: Date, into container: ModelContainer) throws {
      let context = ModelContext(container)
      for daily in days {
        context.insert(DailyStepLogRecord(daily, updatedAt: daily.day.start))
      }
      context.insert(SyncAnchorRecord(lastSyncedDate: anchor))
      try context.save()
    }
  }
#endif
