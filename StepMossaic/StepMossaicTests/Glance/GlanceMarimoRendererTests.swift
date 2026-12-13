import CoreGraphics
import Foundation
import ImageIO
import StepMossaicDomain
import Testing
import UniformTypeIdentifiers

@testable import StepMossaic

@MainActor
@Test("The glance marimo is a 360 px square PNG with a transparent background")
func glanceMarimoIsTransparentPNG() throws {
  // Arrange
  let parameters = MarimoParameters(
    sizeUnit: 0.85, colorLevel: 2, bumpiness: 0.3, seed: 42, totalSteps: 0)

  // Act
  let png = try GlanceMarimoRenderer.pngData(for: parameters)

  // Assert
  let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
  #expect(CGImageSourceGetType(source) as String? == UTType.png.identifier)
  let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
  #expect(image.width == 360)
  #expect(image.height == 360)
  // An alpha channel alone could still be fully opaque, so check actual pixels.
  #expect(try alpha(of: image, x: 0, y: 0) == 0)
  #expect(try alpha(of: image, x: 180, y: 180) == 255)
}

/// The alpha of one pixel, read by drawing it into a 1 × 1 bitmap.
private func alpha(of image: CGImage, x: Int, y: Int) throws -> UInt8 {
  let pixel = try #require(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
  var rgba = [UInt8](repeating: 0, count: 4)
  try rgba.withUnsafeMutableBytes { buffer in
    let context = try #require(
      CGContext(
        data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
  }
  return rgba[3]
}
