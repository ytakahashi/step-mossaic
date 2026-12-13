import StepMossaicGlance
import UIKit
import WidgetKit

/// A `GlanceEntry` with its marimo image loaded, as views cannot read files while
/// WidgetKit renders them.
struct GlanceWidgetEntry: TimelineEntry {
  let date: Date
  let state: GlanceEntry.State
  /// `nil` when there is no image or it could not be read.
  let marimo: UIImage?

  init(_ entry: GlanceEntry, marimo: UIImage?) {
    date = entry.date
    state = entry.state
    self.marimo = marimo
  }
}
