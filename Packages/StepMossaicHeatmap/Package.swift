// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "StepMossaicHeatmap",
  // Kept in step with StepMossaicDomain so `swift test` can run on macOS.
  platforms: [
    .iOS(.v18),
    .macOS(.v26),
  ],
  products: [
    .library(
      name: "StepMossaicHeatmap",
      targets: ["StepMossaicHeatmap"]
    )
  ],
  dependencies: [
    .package(path: "../StepMossaicDomain")
  ],
  targets: [
    .target(
      name: "StepMossaicHeatmap",
      dependencies: ["StepMossaicDomain"]
    ),
    .testTarget(
      name: "StepMossaicHeatmapTests",
      dependencies: ["StepMossaicDomain", "StepMossaicHeatmap"]
    ),
  ],
  swiftLanguageModes: [.v6]
)
