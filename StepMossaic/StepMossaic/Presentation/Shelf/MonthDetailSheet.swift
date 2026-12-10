import StepMossaicDomain
import SwiftUI

/// The month detail presented as a bottom sheet when a shelf marimo is tapped:
/// the month's frozen marimo at full fidelity, its step statistics and heatmap.
///
/// Kept as a single-marimo surface (like Home) so the full-quality `MarimoView`
/// only ever renders one at a time, while the shelf grid stays on cheap
/// thumbnails. The heatmap reuses `HeatmapGrid`, so the day shading matches Home.
struct MonthDetailSheet: View {
  @Environment(\.locale) private var locale

  let marimo: FrozenMarimo
  /// The month's heatmap detail, or `nil` if it could not be built — the sheet then
  /// shows the marimo alone rather than an error.
  let detail: MonthDetail?

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 24) {
          // Full fidelity here, where the marimo is large enough for the texture to
          // read — the one place a frozen month is shown at full size.
          MarimoView(parameters: marimo.parameters)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(maxHeight: 220)

          if let detail {
            stats(detail)
            // The month always fits, so the grid lays out inline and centers rather
            // than scrolling and pinning to the trailing edge like Home.
            HeatmapGrid(
              weeks: detail.weeks,
              orderedWeekdaySymbols: detail.orderedWeekdaySymbols,
              positiveLevelCount: detail.positiveLevelCount,
              referenceColumnCount: detail.referenceColumnCount,
              scrolls: false
            )
            WeekdayRhythmView(
              averages: detail.summary.weekdayAverages,
              calendar: detail.calendar
            )
          }
        }
        .padding()
      }
      .navigationTitle(monthTitle)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          let image = MarimoShareImage(
            marimo: marimo, detail: detail, monthTitle: monthTitle, locale: locale)
          ShareLink(item: image, preview: SharePreview(image.monthTitle, image: image.thumbnail)) {
            Label("Share Marimo", systemImage: "square.and.arrow.up")
          }
          .accessibilityIdentifier("shelf.monthDetail.share")
        }
      }
    }
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
    .accessibilityIdentifier("shelf.monthDetail.sheet")
  }

  private func stats(_ detail: MonthDetail) -> some View {
    let summary = detail.summary
    return VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top) {
        StepStat(title: "Total", steps: summary.totalSteps)
        VStack(alignment: .leading, spacing: 4) {
          StepStat(
            title: "Daily average",
            steps: Int(summary.averageStepsPerAvailableDay.rounded()))
          if let change = summary.previousMonthChange {
            let previous = marimo.yearMonth.previous().interval(calendar: detail.calendar)
            let month = previous.start.start.formatted(
              dateStyle(calendar: detail.calendar).month(.abbreviated))
            let percent = Self.comparisonPercent(change, locale: detail.calendar.locale ?? .current)
            Text("\(percent) vs \(month)")
              .font(.caption)
              .foregroundStyle(.secondary)
              .accessibilityIdentifier("shelf.monthDetail.comparison")
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }

      if let best = summary.bestDay {
        let date = best.day.start.formatted(
          dateStyle(calendar: detail.calendar).month(.abbreviated).day())
        LabeledContent {
          Text("\(date) · \(best.steps, format: .number) steps")
            .monospacedDigit()
        } label: {
          Text("Most steps in a day")
        }
        .font(.subheadline)
        .accessibilityIdentifier("shelf.monthDetail.bestDay")
      }
    }
  }

  /// Displays a signed whole percent, using unsigned zero for changes that round to zero.
  static func comparisonPercent(_ change: Double, locale: Locale) -> String {
    let roundedPercent = (change * 100).rounded()
    let displayedChange = roundedPercent == 0 ? 0 : roundedPercent / 100
    return displayedChange.formatted(
      .percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false))
        .locale(locale))
  }

  /// Formats a shelf date in the Gregorian storage calendar and the user's locale.
  private func dateStyle(calendar: Calendar) -> Date.FormatStyle {
    Date.FormatStyle(
      locale: calendar.locale ?? .current,
      calendar: calendar.stepMossaicGregorian,
      timeZone: calendar.timeZone
    )
  }

  /// The month as a localized "Month Year" heading (e.g. "June 2026").
  ///
  /// `YearMonth` is a Gregorian storage key, so reconstruct and format through a
  /// Gregorian calendar even when the user's current calendar is non-Gregorian.
  private var monthTitle: String {
    let calendar = Calendar.current.stepMossaicGregorian

    var components = DateComponents()
    components.calendar = calendar
    components.year = marimo.yearMonth.year
    components.month = marimo.yearMonth.month
    components.day = 1
    let date = calendar.date(from: components) ?? .now

    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.locale = calendar.locale ?? .current
    formatter.timeZone = calendar.timeZone
    formatter.setLocalizedDateFormatFromTemplate("yMMMM")
    return formatter.string(from: date)
  }
}
