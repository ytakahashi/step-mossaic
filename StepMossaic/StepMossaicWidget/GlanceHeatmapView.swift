import StepMossaicDomain
import StepMossaicHeatmap
import SwiftUI

/// The recent weeks as a static heatmap: weeks as columns and weekdays as rows,
/// placed and shaded like the one on Home.
struct GlanceHeatmapView: View {
  let days: [GlanceDay]
  let levelScale: StepLevelScale

  private let spacing: CGFloat = 3

  var body: some View {
    HStack(alignment: .top, spacing: spacing) {
      ForEach(HeatmapLayout.weeks(for: days, day: \.day, calendar: .current)) { week in
        VStack(spacing: spacing) {
          ForEach(week.slots) { slot in
            RoundedRectangle(cornerRadius: 3)
              .fill(fill(slot))
              .aspectRatio(1, contentMode: .fit)
          }
        }
      }
    }
  }

  private func fill(_ slot: HeatmapSlot<GlanceDay>) -> Color {
    switch slot {
    case .padding: .clear
    case .day(_, let day):
      day.level.heatmapFill(positiveLevelCount: levelScale.positiveLevelCount)
    }
  }
}
