import StepMossaicDomain
import SwiftUI

/// The fixed-size artwork shared for a frozen month. Its heatmap shows activity
/// shades, alongside the monthly total and daily average.
struct MarimoShareCard: View {
  let marimo: FrozenMarimo
  let monthTitle: String
  let detail: MonthDetail?

  var body: some View {
    VStack(spacing: 8) {
      Text(monthTitle)
        .font(.system(.title2, design: .rounded, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.75)

      MarimoView(parameters: marimo.parameters)
        // Leave space for the title and footer within the fixed export height.
        .frame(height: detail == nil ? 260 : 180)

      if let detail {
        HStack(spacing: 20) {
          StepStat(title: "Total", steps: detail.summary.totalSteps)
          StepStat(
            title: "Daily average",
            steps: Int(detail.summary.averageStepsPerAvailableDay.rounded()))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)

        HeatmapGrid(
          weeks: detail.weeks,
          orderedWeekdaySymbols: detail.orderedWeekdaySymbols,
          positiveLevelCount: detail.positiveLevelCount,
          referenceColumnCount: detail.referenceColumnCount,
          scrolls: false,
          fixedCellSize: 12,
          showsMonthLabels: false
        )
        .allowsHitTesting(false)

        Text("Step Mossaic")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .padding(.horizontal, 28)
    .padding(.vertical, 12)
    .frame(width: 360, height: 450)
    .background(Color.white)
    .dynamicTypeSize(.medium)
  }
}
