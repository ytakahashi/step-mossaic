import SwiftUI
import WidgetKit

/// The Home Screen widget: this month's marimo with today's steps, joined by the
/// recent heatmap in the medium size.
@main
struct StepMossaicWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "StepMossaicWidget", provider: GlanceTimelineProvider()) { entry in
      GlanceWidgetView(entry: entry)
        .containerBackground(.background, for: .widget)
    }
    .configurationDisplayName("Marimo")
    .description("This month's marimo and your recent walking rhythm.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
