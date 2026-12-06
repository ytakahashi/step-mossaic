#if DEBUG
  import Foundation
  import StepMossaicDomain

  /// Minimal in-memory `StepSource` for `#if DEBUG` UI-test scenarios. Kept
  /// separate from the unit test target's `FakeStepSource` so the app target
  /// never depends on the test target.
  final class UITestFakeStepSource: StepSource, @unchecked Sendable {
    private var status: HealthAuthorizationStatus
    private let days: [DailySteps]

    init(status: HealthAuthorizationStatus, days: [DailySteps]) {
      self.status = status
      self.days = days
    }

    func authorizationStatus() -> HealthAuthorizationStatus { status }

    func requestAuthorization() async throws {
      // Mirror HealthKit: once asked, the status is no longer "not determined".
      status = .requested
    }

    func earliestSampleDate() async throws -> Date? { days.map(\.day).min()?.start }

    func dailySteps(in interval: DayInterval) async throws -> [DailySteps] {
      days.filter { interval.contains($0.day) }
    }

    func observeTodayUpdates() -> AsyncStream<Void> {
      AsyncStream { $0.finish() }
    }
  }
#endif
