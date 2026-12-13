import Foundation

/// Reads and writes the glance content and its marimo image in one directory.
///
/// The app writes and its extension reads, from separate processes, so every file
/// is replaced atomically and the content never names an image that has not been
/// written yet.
public struct GlanceStore: Sendable {
  public enum LoadResult: Equatable, Sendable {
    case content(GlanceContent)
    /// Nothing is stored, or what is stored cannot be interpreted. Reading again
    /// gives the same result until the app writes.
    case noData
    /// A file exists but could not be read, e.g. before the first unlock after a
    /// restart. Reading again later can succeed.
    case unreadable
  }

  public enum SaveError: Error, Equatable {
    /// The content holds a value `load(calendar:)` would reject.
    case invalidContent
    /// The content names an image that is neither stored nor supplied.
    case missingMarimoImage
  }

  private let directory: URL

  private var contentURL: URL { directory.appending(path: "snapshot.json") }

  /// - Parameter directory: Created on the first save. It is excluded from
  ///   backup, so it should hold nothing else.
  public init(directory: URL) {
    self.directory = directory
  }

  /// Loads the stored content, resolving its dates to local days in `calendar`.
  ///
  /// The image is not checked: content whose image is missing still loads.
  public func load(calendar: Calendar) -> LoadResult {
    let data: Data
    do {
      data = try Data(contentsOf: contentURL)
    } catch CocoaError.fileReadNoSuchFile {
      return .noData
    } catch {
      return .unreadable
    }

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    guard let document = try? decoder.decode(GlanceDocument.self, from: data),
      let content = document.content(calendar: calendar)
    else { return .noData }
    return .content(content)
  }

  /// Whether the image is already stored, so rendering it again can be skipped.
  public func hasMarimoImage(_ name: MarimoImageName) -> Bool {
    FileManager.default.fileExists(atPath: url(for: name).path(percentEncoded: false))
  }

  /// PNG data of a stored image, or `nil` when it is missing or unreadable.
  public func marimoImageData(_ name: MarimoImageName) -> Data? {
    try? Data(contentsOf: url(for: name))
  }

  /// Replaces the stored content and drops images it no longer uses.
  ///
  /// - `marimoPNG` is required only when `content.marimoImage` is not stored yet,
  ///   and is ignored otherwise.
  /// - On failure the previously stored content stays in place.
  public func save(_ content: GlanceContent, marimoPNG: Data?, calendar: Calendar) throws {
    let document = GlanceDocument(content, calendar: calendar)
    // Checked with the reader's own rules before touching any file, so a save that
    // succeeds can always be loaded.
    guard document.content(calendar: calendar) != nil else { throw SaveError.invalidContent }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(document)

    try prepareDirectory()
    // Image first: a reader must never find content naming an image not yet written.
    if let name = content.marimoImage, !hasMarimoImage(name) {
      guard let marimoPNG else { throw SaveError.missingMarimoImage }
      try write(marimoPNG, to: url(for: name))
    }
    try write(data, to: contentURL)

    // The new content is already in place, so a leftover image is not a failed
    // save; the next save tries to remove it again.
    for name in (try? storedImages()) ?? [] where name != content.marimoImage {
      try? FileManager.default.removeItem(at: url(for: name))
    }
  }

  /// Removes the stored content and every image. Returns whether anything was
  /// stored.
  @discardableResult
  public func clear() throws -> Bool {
    var removedAny = false
    do {
      // Content first, so a failure part-way never leaves it naming a removed image.
      try FileManager.default.removeItem(at: contentURL)
      removedAny = true
    } catch CocoaError.fileNoSuchFile {}

    for name in try storedImages() {
      try FileManager.default.removeItem(at: url(for: name))
      removedAny = true
    }
    return removedAny
  }

  private func url(for name: MarimoImageName) -> URL {
    directory.appending(path: name.fileName)
  }

  private func prepareDirectory() throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    // Derived from Health data and rebuilt on every sync, so keep it out of backups.
    var url = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)
  }

  private func write(_ data: Data, to url: URL) throws {
    // Stated explicitly because the extension also reads while the device is locked.
    try data.write(
      to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }

  private func storedImages() throws -> [MarimoImageName] {
    do {
      return try FileManager.default
        .contentsOfDirectory(atPath: directory.path(percentEncoded: false))
        .compactMap(MarimoImageName.init(fileName:))
    } catch CocoaError.fileReadNoSuchFile {
      return []
    }
  }
}
