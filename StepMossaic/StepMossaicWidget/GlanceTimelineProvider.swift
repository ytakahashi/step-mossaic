import Foundation
import StepMossaicGlance
import UIKit
import WidgetKit

/// Connects WidgetKit to the content the app published.
///
/// What to show and when is decided by `GlanceTimelineBuilder`; this only loads
/// the inputs and converts the result to WidgetKit's types.
struct GlanceTimelineProvider: TimelineProvider {
  func placeholder(in context: Context) -> GlanceWidgetEntry {
    GlanceSample.entry(at: .now, calendar: .current)
  }

  func getSnapshot(in context: Context, completion: @escaping (GlanceWidgetEntry) -> Void) {
    // The gallery shows the sample even when real content exists, so the widget
    // explains itself before the app has published anything.
    if context.isPreview {
      completion(GlanceSample.entry(at: .now, calendar: .current))
    } else {
      completion(loadTimeline().entries[0])
    }
  }

  func getTimeline(
    in context: Context, completion: @escaping (Timeline<GlanceWidgetEntry>) -> Void
  ) {
    completion(loadTimeline())
  }

  private func loadTimeline() -> Timeline<GlanceWidgetEntry> {
    // Read per load: the extension's process can outlive a time zone change.
    let calendar = Calendar.current
    let store = try? GlanceStore.appGroup()
    let result = store?.load(calendar: calendar) ?? .noData

    // Every entry shows the same image, so decode it once.
    var marimo: UIImage?
    if case .content(let content) = result, let name = content.marimoImage {
      marimo = store?.marimoImageData(name).flatMap(UIImage.init(data:))
    }

    let timeline = GlanceTimelineBuilder.timeline(for: result, now: .now, calendar: calendar)
    return Timeline(
      entries: timeline.entries.map { GlanceWidgetEntry($0, marimo: marimo) },
      policy: TimelineReloadPolicy(timeline.refresh)
    )
  }
}

extension TimelineReloadPolicy {
  fileprivate init(_ refresh: GlanceTimeline.Refresh) {
    switch refresh {
    case .never: self = .never
    case .after(let date): self = .after(date)
    }
  }
}
