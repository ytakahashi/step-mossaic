import Foundation
import StepMossaicDomain
import Testing

@testable import StepMossaicGlance

private let calendar = makeCalendar()
private let png = Data("png".utf8)

private func fileNames(in directory: URL) throws -> Set<String> {
  Set(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)))
}

@Test("Saved content and its image load back unchanged")
func storeRoundTrips() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let name = MarimoImageName(parameters: makeParameters(), renderVersion: 1)
    let content = makeContent(at: makeDate(2026, 12, 12, 9, 41), marimoImage: name)

    // Act
    try store.save(content, marimoPNG: png, calendar: calendar)

    // Assert
    #expect(store.load(calendar: calendar) == .content(content))
    #expect(store.hasMarimoImage(name))
    #expect(store.marimoImageData(name) == png)
  }
}

@Test("Content without steps or a marimo loads back unchanged")
func storeRoundTripsAbsentValues() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    var content = makeContent(at: makeDate(2026, 12, 12))
    content.todaySteps = nil

    // Act
    try store.save(content, marimoPNG: nil, calendar: calendar)

    // Assert
    #expect(store.load(calendar: calendar) == .content(content))
  }
}

@Test(
  "Calendar dates survive a change of time zone or calendar",
  arguments: ["Pacific/Honolulu", "Pacific/Kiritimati"], [Calendar.Identifier.gregorian, .japanese])
func storeKeepsCalendarDates(timeZone: String, identifier: Calendar.Identifier) throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let tokyo = makeCalendar("Asia/Tokyo")
    let store = GlanceStore(directory: directory)
    try store.save(
      makeContent(at: makeDate(2026, 12, 12, calendar: tokyo), calendar: tokyo), marimoPNG: nil,
      calendar: tokyo)
    var reader = Calendar(identifier: identifier)
    reader.timeZone = TimeZone(identifier: timeZone)!

    // Act
    let result = store.load(calendar: reader)

    // Assert
    guard case .content(let content) = result else {
      Issue.record("Expected content, got \(result)")
      return
    }
    let local = makeCalendar(timeZone)
    #expect(content.day == makeDay(2026, 12, 12, calendar: local))
    #expect(
      content.recentDays.map(\.day) == (10...12).map { makeDay(2026, 12, $0, calendar: local) })
  }
}

@Test("A missing file is no data, while a file that cannot be read is unreadable")
func storeSeparatesMissingFromUnreadable() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let missing = store.load(calendar: calendar)
    // A directory in the file's place exists but fails to read, standing in for
    // data that is still protected.
    try FileManager.default.createDirectory(
      at: directory.appending(path: "snapshot.json"), withIntermediateDirectories: true)

    // Act
    let blocked = store.load(calendar: calendar)

    // Assert
    #expect(missing == .noData)
    #expect(blocked == .unreadable)
  }
}

/// A valid document with one fragment replaced.
private func json(replacing target: String = "", with replacement: String = "") -> String {
  let valid = """
    {"schemaVersion":1,"updatedAt":"2026-12-12T09:41:00Z","day":"2026-12-12","todaySteps":3412,\
    "marimoImage":"marimo-3f9c2a7be1d04c58.png","positiveLevelCount":4,\
    "recentDays":[{"day":"2026-12-11","level":null},{"day":"2026-12-12","level":3}]}
    """
  return target.isEmpty ? valid : valid.replacingOccurrences(of: target, with: replacement)
}

@Test("The documented format loads")
func storeLoadsDocumentedFormat() throws {
  try withTemporaryDirectory { directory in
    // Arrange: guards the invalid cases below, which all derive from this document.
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data(json().utf8).write(to: directory.appending(path: "snapshot.json"))

    // Act
    let result = GlanceStore(directory: directory).load(calendar: calendar)

    // Assert
    guard case .content(let content) = result else {
      Issue.record("Expected content, got \(result)")
      return
    }
    #expect(content.todaySteps == 3_412)
    #expect(content.recentDays.map(\.level) == [nil, StepLevel(rawValue: 3)])
  }
}

@Test(
  "Content that cannot be interpreted is no data",
  arguments: [
    "{",
    json(replacing: #""schemaVersion":1"#, with: #""schemaVersion":2"#),
    json(replacing: #""todaySteps":3412"#, with: #""todaySteps":-1"#),
    json(replacing: #""level":3"#, with: #""level":-1"#),
    json(replacing: #""level":3"#, with: #""level":5"#),
    json(replacing: #""positiveLevelCount":4"#, with: #""positiveLevelCount":0"#),
    json(replacing: "marimo-3f9c2a7be1d04c58.png", with: "../secret.png"),
    json(replacing: "2026-12-12\",\"today", with: "2026-02-30\",\"today"),
    json(replacing: "2026-12-11", with: "2026-12-1"),
    // A gap, and a range that does not end on the content's day.
    json(replacing: "2026-12-11", with: "2026-12-09"),
    json(replacing: #",{"day":"2026-12-12","level":3}"#, with: ""),
  ])
func storeTreatsInvalidContentAsNoData(document: String) throws {
  try withTemporaryDirectory { directory in
    // Arrange
    #expect(document != json())
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data(document.utf8).write(to: directory.appending(path: "snapshot.json"))

    // Act & Assert
    #expect(GlanceStore(directory: directory).load(calendar: calendar) == .noData)
  }
}

@Test("Saving a new image removes the previous one")
func storeRemovesUnusedImages() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let date = makeDate(2026, 12, 12)
    let old = MarimoImageName(parameters: makeParameters(sizeUnit: 0.5), renderVersion: 1)
    let new = MarimoImageName(parameters: makeParameters(sizeUnit: 0.6), renderVersion: 1)
    try store.save(makeContent(at: date, marimoImage: old), marimoPNG: png, calendar: calendar)

    // Act
    try store.save(makeContent(at: date, marimoImage: new), marimoPNG: png, calendar: calendar)

    // Assert
    #expect(try fileNames(in: directory) == ["snapshot.json", new.fileName])
  }
}

@Test("A stored image is reused without supplying its data again")
func storeReusesStoredImage() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let name = MarimoImageName(parameters: makeParameters(), renderVersion: 1)
    try store.save(
      makeContent(at: makeDate(2026, 12, 12), marimoImage: name), marimoPNG: png,
      calendar: calendar)
    let next = makeContent(at: makeDate(2026, 12, 13), marimoImage: name)

    // Act
    try store.save(next, marimoPNG: nil, calendar: calendar)

    // Assert
    #expect(store.load(calendar: calendar) == .content(next))
    #expect(store.marimoImageData(name) == png)
  }
}

@Test("Content naming an unavailable image is refused and the stored content kept")
func storeRefusesMissingImage() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let stored = makeContent(at: makeDate(2026, 12, 12))
    try store.save(stored, marimoPNG: nil, calendar: calendar)
    let name = MarimoImageName(parameters: makeParameters(), renderVersion: 1)

    // Act & Assert
    #expect(throws: GlanceStore.SaveError.missingMarimoImage) {
      try store.save(
        makeContent(at: makeDate(2026, 12, 13), marimoImage: name), marimoPNG: nil,
        calendar: calendar)
    }
    #expect(store.load(calendar: calendar) == .content(stored))
  }
}

@Test("Content that could not be loaded back is refused before any file changes")
func storeRefusesInvalidContent() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let stored = makeContent(
      at: makeDate(2026, 12, 12),
      marimoImage: MarimoImageName(parameters: makeParameters(), renderVersion: 1))
    try store.save(stored, marimoPNG: png, calendar: calendar)
    let files = try fileNames(in: directory)
    // A new image proves that the check also runs before the image is written.
    var invalid = makeContent(
      at: makeDate(2026, 12, 13),
      marimoImage: MarimoImageName(parameters: makeParameters(), renderVersion: 2))
    invalid.todaySteps = -1

    // Act & Assert
    #expect(throws: GlanceStore.SaveError.invalidContent) {
      try store.save(invalid, marimoPNG: png, calendar: calendar)
    }
    #expect(store.load(calendar: calendar) == .content(stored))
    #expect(try fileNames(in: directory) == files)
  }
}

@Test("Up to five full weeks of recent days load, and more is no data", arguments: [35, 36])
func storeLimitsRecentDays(count: Int) throws {
  try withTemporaryDirectory { directory in
    // Arrange: written directly, because saving already refuses the longer range.
    let lastDay = makeDay(2026, 12, 12)
    var content = makeContent(at: makeDate(2026, 12, 12))
    content.recentDays = (0..<count).reversed().map {
      GlanceDay(day: lastDay.adding(days: -$0, calendar: calendar), level: nil)
    }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try encoder.encode(GlanceDocument(content, calendar: calendar))
      .write(to: directory.appending(path: "snapshot.json"))

    // Act
    let result = GlanceStore(directory: directory).load(calendar: calendar)

    // Assert
    #expect(result == (count <= 35 ? .content(content) : .noData))
  }
}

@Test("Content still loads after its image is lost")
func storeLoadsContentWithoutImageFile() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let name = MarimoImageName(parameters: makeParameters(), renderVersion: 1)
    let content = makeContent(at: makeDate(2026, 12, 12), marimoImage: name)
    try store.save(content, marimoPNG: png, calendar: calendar)
    try FileManager.default.removeItem(at: directory.appending(path: name.fileName))

    // Act & Assert
    #expect(store.load(calendar: calendar) == .content(content))
    #expect(store.marimoImageData(name) == nil)
  }
}

@Test("Clearing removes the content and images, and tolerates an empty store")
func storeClears() throws {
  try withTemporaryDirectory { directory in
    // Arrange
    let store = GlanceStore(directory: directory)
    let clearedEmptyStore = try store.clear()
    let name = MarimoImageName(parameters: makeParameters(), renderVersion: 1)
    try store.save(
      makeContent(at: makeDate(2026, 12, 12), marimoImage: name), marimoPNG: png,
      calendar: calendar)

    // Act
    let cleared = try store.clear()

    // Assert
    #expect(!clearedEmptyStore)
    #expect(cleared)
    #expect(store.load(calendar: calendar) == .noData)
    #expect(try fileNames(in: directory).isEmpty)
  }
}

@Test("The directory is excluded from backup")
func storeExcludesDirectoryFromBackup() throws {
  try withTemporaryDirectory { directory in
    // Act
    try GlanceStore(directory: directory).save(
      makeContent(at: makeDate(2026, 12, 12)), marimoPNG: nil, calendar: calendar)

    // Assert
    let values = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
    #expect(values.isExcludedFromBackup == true)
  }
}
