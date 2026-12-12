import StepMossaicDomain
import SwiftUI
import Testing

@testable import StepMossaicHeatmap

@Test("No data, an empty day, and an active day have distinct fills")
func heatmapFillSeparatesDayStates() {
  // Arrange
  let noData: StepLevel? = nil
  let emptyDay: StepLevel? = .empty
  let activeDay: StepLevel? = StepLevel(rawValue: 1)

  // Act
  let fills = [noData, emptyDay, activeDay].map { $0.heatmapFill(positiveLevelCount: 4) }

  // Assert
  #expect(Set(fills).count == 3)
}

@Test("Positive levels ramp up to the darkest green at the top level")
func heatmapFillRampsWithLevel() {
  // Arrange
  let levels: [StepLevel?] = (1...4).map { StepLevel(rawValue: $0) }

  // Act
  let opacities = levels.map {
    $0.heatmapFill(positiveLevelCount: 4).resolve(in: EnvironmentValues()).opacity
  }

  // Assert
  #expect(opacities == opacities.sorted())
  #expect(Set(opacities).count == levels.count)
  #expect(abs(opacities[3] - 0.85) < 0.001)
}

@Test("A cell's fill depends on its level and not on its step count")
func cellFillMatchesLevelFill() {
  // Arrange
  let level = StepLevel(rawValue: 2)
  let quiet = StepHeatmapCellState.available(steps: 10, level: level)
  let busy = StepHeatmapCellState.available(steps: 20_000, level: level)
  let noData: StepLevel? = nil

  // Act
  let expected = Optional(level).heatmapFill(positiveLevelCount: 4)

  // Assert
  #expect(quiet.fill(positiveLevelCount: 4) == expected)
  #expect(busy.fill(positiveLevelCount: 4) == expected)
  #expect(
    StepHeatmapCellState.unavailable.fill(positiveLevelCount: 4)
      == noData.heatmapFill(positiveLevelCount: 4))
}
