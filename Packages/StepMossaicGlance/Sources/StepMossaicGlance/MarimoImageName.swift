import Foundation
import StepMossaicDomain

/// File name of a rendered marimo, derived from everything that affects its look.
///
/// - Equal inputs give the same name on every launch, so an existing file can be
///   reused instead of rendered again.
/// - Only names of the generated form can exist, so a name read from disk can
///   never point outside the directory it is resolved against.
public struct MarimoImageName: Hashable, Sendable {
  public let fileName: String

  private static let prefix = "marimo-"
  private static let suffix = ".png"
  private static let hashLength = 16

  /// Names the image of `parameters` drawn by revision `renderVersion` of the
  /// renderer. Raise the version whenever the same parameters draw differently.
  ///
  /// `totalSteps` is ignored because it is not drawn.
  public init(parameters: MarimoParameters, renderVersion: Int) {
    let hash = Self.fnv1a([
      UInt64(bitPattern: Int64(renderVersion)),
      parameters.sizeUnit.bitPattern,
      parameters.colorLevel.bitPattern,
      parameters.bumpiness.bitPattern,
      parameters.seed,
    ])
    let hex = String(hash, radix: 16)
    let padding = String(repeating: "0", count: Self.hashLength - hex.count)
    fileName = Self.prefix + padding + hex + Self.suffix
  }

  /// Accepts only a name `init(parameters:renderVersion:)` could have produced.
  public init?(fileName: String) {
    guard fileName.hasPrefix(Self.prefix), fileName.hasSuffix(Self.suffix) else { return nil }
    let hash = fileName.dropFirst(Self.prefix.count).dropLast(Self.suffix.count)
    guard hash.utf8.count == Self.hashLength,
      hash.utf8.allSatisfy({ (0x30...0x39).contains($0) || (0x61...0x66).contains($0) })
    else { return nil }
    self.fileName = fileName
  }

  /// 64-bit FNV-1a. `Hasher` is seeded per process, so its values cannot name a
  /// file that outlives the launch.
  private static func fnv1a(_ words: [UInt64]) -> UInt64 {
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for word in words {
      for shift in stride(from: 0, to: 64, by: 8) {
        hash ^= (word >> UInt64(shift)) & 0xff
        hash &*= 0x0000_0100_0000_01b3
      }
    }
    return hash
  }
}
