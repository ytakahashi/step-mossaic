import Foundation
import ImageIO
import StepMossaicDomain
import StepMossaicHeatmap
import Testing
import UniformTypeIdentifiers

@testable import StepMossaic

@MainActor
@Test(
  "Marimo export produces a 1080 × 1350 PNG with or without month detail", arguments: [true, false])
func marimoShareImageExportsPNG(hasDetail: Bool) throws {
  // Arrange
  let marimo = sampleMarimo
  let image = MarimoShareImage(
    marimo: marimo,
    detail: hasDetail ? sampleDetail(for: marimo.yearMonth) : nil,
    monthTitle: "September 2026",
    locale: Locale(identifier: "en_US")
  )

  // Act
  let png = try image.pngData()

  // Assert
  let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
  #expect(CGImageSourceGetType(source) as String? == UTType.png.identifier)
  let bitmap = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
  #expect(bitmap.width == 1080)
  #expect(bitmap.height == 1350)
}

@MainActor
@Test("Marimo share preview exports a small PNG thumbnail")
func marimoShareImageExportsThumbnail() throws {
  // Arrange
  let thumbnail = MarimoShareImage.Thumbnail(marimo: sampleMarimo)

  // Act
  let png = try thumbnail.pngData()

  // Assert
  let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
  #expect(CGImageSourceGetType(source) as String? == UTType.png.identifier)
  let bitmap = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
  #expect(bitmap.width == 144)
  #expect(bitmap.height == 144)
}

/// A visible frozen marimo with a stable seed for rendering tests.
private let sampleMarimo = FrozenMarimo(
  yearMonth: YearMonth(year: 2026, month: 9),
  sizeUnit: 0.85,
  colorLevel: 2,
  bumpiness: 0.3,
  seed: 42,
  totalSteps: 1_234_567,
  frozenAt: makeDate(2026, 10, 1),
  isLocked: true
)

@MainActor
private func sampleDetail(for month: YearMonth) -> MonthDetail {
  let interval = month.interval(calendar: testCalendar)
  let steps = [interval.start: sampleMarimo.totalSteps]
  let coverage = StepDataCoverage(firstAvailableDay: interval.start, lastSyncedDay: interval.end)
  let levelScale = StepLevelScale()
  let heatmap = StepHeatmapGenerator.heatmap(
    for: interval, stepsByDay: steps, coverage: coverage, calendar: testCalendar,
    levelScale: levelScale)
  return MonthDetail(
    weeks: HeatmapLayout.weeks(for: heatmap.cells, day: \.day, calendar: testCalendar),
    orderedWeekdaySymbols: testCalendar.orderedVeryShortWeekdaySymbols,
    positiveLevelCount: levelScale.positiveLevelCount,
    referenceColumnCount: HeatmapLayout.weekCount(for: interval, calendar: testCalendar),
    summary: MonthlyStepSummaryCalculator.summary(
      for: month, stepsByDay: steps, previousStepsByDay: [:], coverage: coverage,
      today: interval.end, calendar: testCalendar),
    calendar: testCalendar
  )
}
