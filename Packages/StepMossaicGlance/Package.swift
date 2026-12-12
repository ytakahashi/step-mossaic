// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "StepMossaicGlance",
  // Kept in step with StepMossaicDomain so `swift test` can run on macOS.
  platforms: [
    .iOS(.v18),
    .macOS(.v26),
  ],
  products: [
    .library(
      name: "StepMossaicGlance",
      targets: ["StepMossaicGlance"]
    )
  ],
  dependencies: [
    .package(path: "../StepMossaicDomain")
  ],
  targets: [
    .target(
      name: "StepMossaicGlance",
      dependencies: ["StepMossaicDomain"]
    ),
    .testTarget(
      name: "StepMossaicGlanceTests",
      dependencies: ["StepMossaicDomain", "StepMossaicGlance"]
    ),
  ],
  swiftLanguageModes: [.v6]
)
