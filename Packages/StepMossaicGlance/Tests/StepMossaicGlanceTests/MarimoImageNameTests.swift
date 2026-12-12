import Foundation
import StepMossaicDomain
import Testing

@testable import StepMossaicGlance

@Test("The image name is stable across launches and ignores the step total")
func imageNameIsStable() {
  // Act
  let name = MarimoImageName(parameters: makeParameters(totalSteps: 1), renderVersion: 1)
  let otherTotal = MarimoImageName(parameters: makeParameters(totalSteps: 2), renderVersion: 1)

  // Assert
  #expect(name == otherTotal)
  // A literal, because a per-process hash would still agree with itself here.
  #expect(name.fileName == "marimo-0be0f36daac08f27.png")
}

@Test("Anything that changes the drawing changes the image name")
func imageNameReflectsDrawingInputs() {
  // Arrange
  let variants = [
    (makeParameters(), 1),
    (makeParameters(), 2),
    (makeParameters(sizeUnit: 0.51), 1),
    (makeParameters(colorLevel: 2.1), 1),
    (makeParameters(bumpiness: 0.31), 1),
    (makeParameters(seed: 202611), 1),
  ]

  // Act
  let names = variants.map { MarimoImageName(parameters: $0.0, renderVersion: $0.1) }

  // Assert
  #expect(Set(names).count == variants.count)
}

@Test(
  "Only generated names are accepted",
  arguments: [
    "../marimo-0123456789abcdef.png",
    "marimo-../../../../../.png",
    "marimo-0123456789ABCDEF.png",
    "marimo-0123456789abcde.png",
    "marimo-0123456789abcdef.jpg",
    "snapshot.json",
    "",
  ])
func imageNameRejectsForeignNames(fileName: String) {
  // Act & Assert
  #expect(MarimoImageName(fileName: fileName) == nil)
}

@Test("A generated name is read back as the same name")
func imageNameRoundTrips() {
  // Arrange
  let name = MarimoImageName(parameters: makeParameters(), renderVersion: 1)

  // Act & Assert
  #expect(MarimoImageName(fileName: name.fileName) == name)
}
