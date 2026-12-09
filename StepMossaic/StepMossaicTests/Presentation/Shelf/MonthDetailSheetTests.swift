import Foundation
import Testing

@testable import StepMossaic

@MainActor
@Test(
  "Comparison displays unsigned zero and signs changes at the rounding boundary",
  arguments: [(-0.005, "-1%"), (-0.004, "0%"), (0.0, "0%"), (0.004, "0%"), (0.005, "+1%")]
)
func monthDetailComparisonPercent(change: Double, expected: String) {
  // Arrange
  let locale = Locale(identifier: "en_US")

  // Act & Assert
  #expect(MonthDetailSheet.comparisonPercent(change, locale: locale) == expected)
}
