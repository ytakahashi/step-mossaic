import StepMossaicDomain
import SwiftUI

/// Shows the month's weekday averages on a shared scale, with exact counts
/// available via selection and accessibility labels.
struct WeekdayRhythmView: View {
  let averages: [MonthlyStepSummary.WeekdayAverage]
  let calendar: Calendar

  @State private var selectedWeekday: Int?
  private let barAreaHeight: CGFloat = 40

  var body: some View {
    let maximum = averages.compactMap(\.averageSteps).max() ?? 0
    VStack(alignment: .leading, spacing: 8) {
      Text("Weekday rhythm")
        .font(.subheadline)
        .accessibilityAddTraits(.isHeader)

      HStack(spacing: 4) {
        ForEach(averages, id: \.weekday) { item in
          if let average = item.averageSteps {
            let selected = selectedWeekday == item.weekday
            Button {
              selectedWeekday = selected ? nil : item.weekday
            } label: {
              column(
                weekday: item.weekday,
                barHeight: maximum > 0 ? barAreaHeight * CGFloat(average / maximum) : 0,
                selected: selected
              )
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(averageLabel(weekday: item.weekday, average: average))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("shelf.monthDetail.weekday.\(item.weekday)")
          } else {
            column(weekday: item.weekday, barHeight: nil, selected: false)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(Text("\(weekdayName(item.weekday)), no data"))
          }
        }
      }

      if let selectedWeekday,
        let average = averages.first(where: { $0.weekday == selectedWeekday })?.averageSteps
      {
        averageLabel(weekday: selectedWeekday, average: average)
          .font(.caption)
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
    }
  }

  private func column(weekday: Int, barHeight: CGFloat?, selected: Bool) -> some View {
    VStack(spacing: 4) {
      Group {
        if let barHeight {
          // A baseline mark distinguishes an available zero average from an empty slot.
          RoundedRectangle(cornerRadius: 3)
            .fill(Color.primary.opacity(selected ? 0.85 : 0.45))
            .frame(width: 16, height: max(2, barHeight))
        } else {
          Color.clear
        }
      }
      .frame(height: barAreaHeight, alignment: .bottom)

      Text(calendar.shortStandaloneWeekdaySymbols[weekday - 1])
        .font(.caption2)
        .foregroundStyle(selected ? .primary : .secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
    .frame(maxWidth: .infinity)
  }

  private func weekdayName(_ weekday: Int) -> String {
    calendar.standaloneWeekdaySymbols[weekday - 1]
  }

  private func averageLabel(weekday: Int, average: Double) -> Text {
    Text("\(weekdayName(weekday)), average \(Int(average.rounded()), format: .number) steps")
  }
}
