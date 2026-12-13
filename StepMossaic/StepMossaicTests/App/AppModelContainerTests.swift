import Foundation
import SwiftData
import Testing

@testable import StepMossaic

@MainActor
@Test("Keeps the store in the app's own container, not the App Group")
func storeStaysInAppContainer() {
  // Act
  let url = AppModelContainer.configuration(inMemory: false).url

  // Assert
  // The location used before the app had an App Group, so updates keep their data.
  #expect(
    url.standardizedFileURL
      == URL.applicationSupportDirectory.appending(path: "default.store").standardizedFileURL)
}

@MainActor
@Test("Excludes a directory from backups, whether or not it exists yet")
func directoryIsExcludedFromBackup() throws {
  // Arrange
  let directory = FileManager.default.temporaryDirectory
    .appending(path: "AppModelContainerTests-\(UUID().uuidString)", directoryHint: .isDirectory)
  defer { try? FileManager.default.removeItem(at: directory) }

  // Act
  try AppModelContainer.excludeFromBackup(directory)
  try AppModelContainer.excludeFromBackup(directory)

  // Assert
  let values = try URL(filePath: directory.path)
    .resourceValues(forKeys: [.isExcludedFromBackupKey])
  #expect(values.isExcludedFromBackup == true)
}
