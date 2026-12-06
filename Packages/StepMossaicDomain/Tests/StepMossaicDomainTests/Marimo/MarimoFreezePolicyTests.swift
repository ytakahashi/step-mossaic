import Foundation
import Testing

@testable import StepMossaicDomain

private let defaultCalendar = TestCalendar.utc

private func lockState(
  _ yearMonth: YearMonth,
  now: Day,
  gracePeriodDays: Int,
  calendar: Calendar = defaultCalendar
) -> MarimoLockState {
  MarimoFreezePolicy(gracePeriodDays: gracePeriodDays)
    .lockState(for: yearMonth, now: now, calendar: calendar)
}

@Test("The current month is growing")
func currentMonthIsGrowing() {
  // Act: mid-month of the same month.
  let state = lockState(
    YearMonth(year: 2026, month: 6), now: makeDay(2026, 6, 15), gracePeriodDays: 5)

  // Assert
  #expect(state == .growing)
}

@Test("A future month is growing, since it cannot freeze before it starts")
func futureMonthIsGrowing() {
  // Act: now is in June, the month is July.
  let state = lockState(
    YearMonth(year: 2026, month: 7), now: makeDay(2026, 6, 15), gracePeriodDays: 5)

  // Assert
  #expect(state == .growing)
}

@Test("A past month is in grace from the next month start through the grace period")
func pastMonthIsGraceWithinGracePeriod() {
  // Arrange: May's marimo, 5-day grace. Grace covers 6/1...6/5.
  let may = YearMonth(year: 2026, month: 5)

  // Act & Assert
  #expect(lockState(may, now: makeDay(2026, 6, 1), gracePeriodDays: 5) == .grace)
  #expect(lockState(may, now: makeDay(2026, 6, 5), gracePeriodDays: 5) == .grace)
}

@Test("A past month locks once the grace period ends")
func pastMonthLocksAfterGracePeriod() {
  // Arrange: May's marimo, 5-day grace. 6/6 is the first locked day.
  let may = YearMonth(year: 2026, month: 5)

  // Act & Assert
  #expect(lockState(may, now: makeDay(2026, 6, 6), gracePeriodDays: 5) == .locked)
  #expect(lockState(may, now: makeDay(2026, 6, 30), gracePeriodDays: 5) == .locked)
}

@Test("Injected calendar timezone is honored while year and month remain Gregorian")
func lockStateUsesGregorianYearMonthWithInjectedTimeZone() {
  // Arrange: the Japanese calendar would read 2026 as an era year if the policy
  // did not force Gregorian year/month components.
  let may = YearMonth(year: 2026, month: 5)
  let now = makeDay(2026, 6, 6, calendar: TestCalendar.tokyo)

  // Act
  let state = lockState(may, now: now, gracePeriodDays: 5, calendar: TestCalendar.japaneseTokyo)

  // Assert
  #expect(state == .locked)
}

@Test("A zero-day grace locks on the first day of the next month")
func zeroGracePeriodLocksImmediately() {
  // Act: no grace window, so the next month's first day is already locked.
  let state = lockState(
    YearMonth(year: 2026, month: 5), now: makeDay(2026, 6, 1), gracePeriodDays: 0)

  // Assert
  #expect(state == .locked)
}

@Test("The earliest unlocked month advances when the previous month's grace ends")
func earliestUnlockedMonthFollowsGraceBoundary() {
  // Arrange
  let policy = MarimoFreezePolicy(gracePeriodDays: 5)
  let december = YearMonth(year: 2025, month: 12)
  let january = YearMonth(year: 2026, month: 1)

  // Act & Assert
  #expect(
    policy.earliestUnlockedMonth(now: makeDay(2026, 1, 5), calendar: defaultCalendar) == december)
  #expect(
    policy.earliestUnlockedMonth(now: makeDay(2026, 1, 6), calendar: defaultCalendar) == january)
}

@Test("With zero grace days, only the current month is unlocked on its first day")
func earliestUnlockedMonthWithZeroGrace() {
  // Arrange
  let policy = MarimoFreezePolicy(gracePeriodDays: 0)

  // Act & Assert
  #expect(
    policy.earliestUnlockedMonth(now: makeDay(2026, 6, 1), calendar: defaultCalendar)
      == YearMonth(year: 2026, month: 6))
}

@Test("The earliest unlocked month can precede the previous month during a long grace period")
func earliestUnlockedMonthWithMultiMonthGrace() {
  // Arrange: January stays in grace through March 2 in a non-leap year.
  let policy = MarimoFreezePolicy(gracePeriodDays: 30)

  // Act & Assert
  #expect(
    policy.earliestUnlockedMonth(now: makeDay(2026, 3, 2), calendar: defaultCalendar)
      == YearMonth(year: 2026, month: 1))
  #expect(
    policy.earliestUnlockedMonth(now: makeDay(2026, 3, 3), calendar: defaultCalendar)
      == YearMonth(year: 2026, month: 2))
}
