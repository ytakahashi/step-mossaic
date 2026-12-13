import StepMossaicDomain
import StepMossaicGlance
import SwiftUI
import WidgetKit

/// Lays out one entry for the widget's size.
struct GlanceWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: GlanceWidgetEntry

  var body: some View {
    switch entry.state {
    case .noData:
      VStack(alignment: .leading, spacing: 4) {
        GlanceMarimoView(image: nil)
          .accessibilityHidden(true)
        // Why there is no data cannot be told from here, so only say what helps.
        Text("Open Step Mossaic")
          .font(.caption)
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    case .content(let display):
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 4) {
          marimo(display)
          GlanceStepsView(steps: display.todaySteps, updatedAt: display.updatedAt)
        }
        if family == .systemMedium {
          GlanceHeatmapView(days: display.recentDays, levelScale: display.levelScale)
            .accessibilityHidden(true)
        }
      }
    }
  }

  private func marimo(_ display: GlanceDisplay) -> some View {
    let month = display.marimoMonth.interval(calendar: .current).start.start
    return GlanceMarimoView(image: entry.marimo)
      .overlay(alignment: .topLeading) {
        // Last month's marimo stays until the app opens, so say which month it is.
        if !display.isMarimoMonthCurrent {
          Text(month, format: .dateTime.month(.abbreviated))
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        display.isMarimoMonthCurrent
          ? Text("This month's marimo")
          : Text("\(month, format: .dateTime.month(.wide)) marimo"))
  }
}

/// The marimo image, or a plain silhouette when there is none to show.
private struct GlanceMarimoView: View {
  let image: UIImage?

  var body: some View {
    Group {
      if let image {
        Image(uiImage: image)
          .resizable()
          // Tinted and clear appearances flatten an image to one color by default,
          // which would lose the marimo's shading.
          .widgetAccentedRenderingMode(.desaturated)
          .scaledToFit()
      } else {
        Circle()
          .fill(.secondary.opacity(0.2))
          .scaledToFit()
          .padding(12)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

/// Today's steps with the time they were current, as the app may not have been
/// opened since.
private struct GlanceStepsView: View {
  @Environment(\.redactionReasons) private var redactionReasons
  /// `nil` when today's steps are not known.
  let steps: Int?
  /// `nil` when the steps are not from today.
  let updatedAt: Date?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text(steps?.formatted() ?? "—")
          .font(.system(.title3, design: .rounded, weight: .semibold))
          .monospacedDigit()
        Text("steps")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      if let updatedAt {
        Text(updatedAt, style: .time)
          .font(.caption2)
          .foregroundStyle(.secondary)
      }
    }
    .lineLimit(1)
    .minimumScaleFactor(0.7)
    .privacySensitive()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel)
  }

  private var accessibilityLabel: Text {
    // A label replaces the redacted text, so it must not reveal the number itself.
    if redactionReasons.contains(.privacy) { return Text("Today's steps hidden") }
    guard let steps else { return Text("Today's steps not available yet") }
    guard let updatedAt else { return Text("\(steps) steps today") }
    return Text("\(steps) steps today, updated at \(updatedAt, style: .time)")
  }
}
