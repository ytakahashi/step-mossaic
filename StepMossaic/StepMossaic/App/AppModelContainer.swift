import Foundation
import SwiftData

enum AppModelContainer {
  /// Builds the app's SwiftData container.
  ///
  /// The on-disk store is private to the app and left out of device backups.
  /// `inMemory` backs the store with volatile storage for previews and tests so
  /// they never touch the on-disk container the running app uses.
  static func make(inMemory: Bool = false) throws -> ModelContainer {
    let configuration = configuration(inMemory: inMemory)
    if !inMemory {
      try excludeFromBackup(configuration.url.deletingLastPathComponent())
    }
    return try ModelContainer(for: schema, configurations: [configuration])
  }

  static func configuration(inMemory: Bool) -> ModelConfiguration {
    ModelConfiguration(
      schema: schema,
      isStoredInMemoryOnly: inMemory,
      // The default moves the store into the App Group, which would share the
      // whole step history with the widget and leave a copy at the old location
      // that Rebuild cache never deletes.
      groupContainer: .none
    )
  }

  /// Keeps everything in `directory` out of iCloud and computer backups, creating
  /// it if needed. The store holds step data that is read again from Health.
  ///
  /// Takes the directory rather than the store file, because SQLite adds and
  /// removes files next to the store that hold the same data.
  static func excludeFromBackup(_ directory: URL) throws {
    // Missing on a first launch, as SwiftData has not created the store yet.
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var directory = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try directory.setResourceValues(values)
  }

  private static let schema = Schema([
    DailyStepLogRecord.self,
    FrozenMarimoRecord.self,
    SyncAnchorRecord.self,
  ])
}
