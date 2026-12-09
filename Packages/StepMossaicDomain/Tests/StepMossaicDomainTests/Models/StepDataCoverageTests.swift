import Foundation
import Testing

@testable import StepMossaicDomain

@Test("Days within the synced range are available")
func coverageMarksDaysWithinRangeAvailable() {
  // Arrange
  let coverage = StepDataCoverage(
    firstAvailableDay: makeDay(2026, 6, 1),
    lastSyncedDay: makeDay(2026, 6, 20)
  )

  // Act & Assert: both bounds are inclusive.
  #expect(coverage.isAvailable(makeDay(2026, 6, 1)))
  #expect(coverage.isAvailable(makeDay(2026, 6, 20)))
}

@Test("Days outside the synced range are unavailable, not zero steps")
func coverageMarksDaysOutsideRangeUnavailable() {
  // Arrange
  let coverage = StepDataCoverage(
    firstAvailableDay: makeDay(2026, 6, 1),
    lastSyncedDay: makeDay(2026, 6, 20)
  )

  // Act & Assert: the days just outside each bound are unavailable.
  #expect(!coverage.isAvailable(makeDay(2026, 5, 31)))
  #expect(!coverage.isAvailable(makeDay(2026, 6, 21)))
}

@Test("Nil firstAvailableDay means no day is available")
func coverageWithoutFirstAvailableDayHasNoAvailability() {
  // Arrange: coverage with no available data at all.
  let coverage = StepDataCoverage(
    firstAvailableDay: nil,
    lastSyncedDay: makeDay(2026, 6, 20)
  )

  // Act & Assert: even a day before lastSyncedDay is unavailable.
  #expect(!coverage.isAvailable(makeDay(2026, 6, 10)))
}

@Test("Clipping coverage within the synced range includes the cutoff day")
func coverageClipsAtInclusiveCutoff() {
  // Arrange
  let start = makeDay(2026, 6, 1)
  let cutoff = makeDay(2026, 6, 10)
  let end = makeDay(2026, 6, 20)
  let coverage = StepDataCoverage(firstAvailableDay: start, lastSyncedDay: end)

  // Act
  let clipped = coverage.clipped(through: cutoff)

  // Assert
  #expect(clipped.firstAvailableDay == start)
  #expect(clipped.lastSyncedDay == cutoff)
  #expect(clipped.isAvailable(cutoff))
  #expect(!clipped.isAvailable(end))
}

@Test("Clipping coverage before its first available day leaves no availability")
func coverageClipsBeforeFirstAvailableDay() {
  // Arrange
  let cutoff = makeDay(2026, 5, 31)
  let coverage = StepDataCoverage(
    firstAvailableDay: makeDay(2026, 6, 1),
    lastSyncedDay: makeDay(2026, 6, 20))

  // Act
  let clipped = coverage.clipped(through: cutoff)

  // Assert
  #expect(clipped.firstAvailableDay == nil)
  #expect(clipped.lastSyncedDay == cutoff)
}
