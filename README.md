# Step Mossaic

Step Mossaic is an iPhone app that visualizes daily walking rhythm with a heatmap and monthly marimo-like artifacts.

## Current Structure

```text
StepMossaic/
  StepMossaic.xcodeproj
  StepMossaic/
    App/                 App-level setup such as SwiftData container wiring
    Data/Persistence/    SwiftData cache models (@Model records)
    Data/Mapping/        Record <-> domain value conversions
    Data/Repositories/   SwiftData-backed StepLogStore / MarimoStore
    Glance/              Publishing of synced data to the App Group for the widget
    Presentation/        SwiftUI screens and shared UI components
  StepMossaicTests/
  StepMossaicUITests/
  StepMossaicWidget/     Home Screen widget extension; shows what the app published

Packages/
  StepMossaicDomain/     Local Swift package for pure domain logic
  StepMossaicHeatmap/    Local Swift package for heatmap colors and weekday-aligned layout
  StepMossaicGlance/     Local Swift package for the data shown outside the app
```

## Architecture

The app is organized as MVVM with a layered dependency direction:

```text
Presentation -> Domain <- Data
```

- `StepMossaicDomain` is a local Swift package with no SwiftUI, SwiftData, UIKit, or HealthKit dependency.
- `StepMossaicHeatmap` is a local Swift package that decides how a heatmap reads:
  the color of each level and the weekday-aligned placement of days. It depends on
  `StepMossaicDomain` and SwiftUI, never on the app. Deriving levels from steps
  stays in the domain.
- `StepMossaicGlance` is a local Swift package that stores the data shown outside the
  app and decides what to show from it over time. It depends on `StepMossaicDomain`
  and Foundation only, so it runs in tests without WidgetKit.
- App-side `Data` implements the Domain store protocols against SwiftData
  (`SwiftDataStepLogStore`, `SwiftDataMarimoStore`); these are main-actor isolated
  because they wrap a single, non-`Sendable` `ModelContext`. The HealthKit
  `StepSource` implementation is not yet wired.
- `StepMossaicWidget` only reads what the app stored through `StepMossaicGlance`. It
  never queries HealthKit or draws a marimo, which would come close to the memory
  limit of an extension.
- App-side `Presentation` currently contains the initial `TabView` skeleton: Home, Shelf, and Settings.

## Verification

Following commands are also configured using [justfile](./justfile) (`just`) and [lefthook.yml](./lefthook.yml) (`lefthook`).

`xcbeautify` is optional but recommended for Xcode command output.

### Test Categories

- Domain package tests (`Packages/StepMossaicDomain/Tests`)
  - Pure domain logic.
  - Runs without an iOS simulator.
- Heatmap package tests (`Packages/StepMossaicHeatmap/Tests`)
  - Heatmap colors and layout.
  - Runs without an iOS simulator.
- Glance package tests (`Packages/StepMossaicGlance/Tests`)
  - File storage and timeline decisions.
  - Runs without an iOS simulator.
- App unit tests (`StepMossaic/StepMossaicTests`)
  - App-side unit tests, including SwiftData stores with in-memory persistence.
  - Run through the `StepMossaicUnitTests` scheme.
  - This scheme references only `StepMossaicTests.xctest`, so it does not build
    or sign the UI test bundle.
- UI tests (`StepMossaic/StepMossaicUITests`)
  - Launches the app in a simulator.
  - Run through the `StepMossaicUITests` scheme.
  - These are slower because Xcode must build, install, sign, and launch the app
    and UI test runner on a concrete simulator.

The app scheme (`StepMossaic`) remains available for normal app build/run
workflows. For command-line testing, prefer the dedicated unit/UI test schemes so
the intended test target is explicit.

### Run Tests

Run the pure domain package tests:

```sh
swift test --package-path Packages/StepMossaicDomain
```

Run the heatmap package tests:

```sh
swift test --package-path Packages/StepMossaicHeatmap
```

Run the glance package tests:

```sh
swift test --package-path Packages/StepMossaicGlance
```

Run app unit tests on a concrete simulator:

```sh
xcodebuild test \
  -project StepMossaic/StepMossaic.xcodeproj \
  -scheme StepMossaicUnitTests \
  -destination id=<SIMULATOR-UDID> | xcbeautify
```

Run UI tests only when needed:

```sh
xcodebuild test \
  -project StepMossaic/StepMossaic.xcodeproj \
  -scheme StepMossaicUITests \
  -destination id=<SIMULATOR-UDID> | xcbeautify
```

For a faster build-only smoke check, use a generic simulator destination. This
does not run tests on a booted simulator:

```sh
xcodebuild build-for-testing \
  -project StepMossaic/StepMossaic.xcodeproj \
  -scheme StepMossaicUnitTests \
  -destination 'generic/platform=iOS Simulator' | xcbeautify
```

List available simulator IDs:

```sh
xcrun simctl list devices available
```

## Format and Lint

Format Swift files:

```sh
xcrun swift-format format --in-place --recursive --parallel StepMossaic/StepMossaic StepMossaic/StepMossaicTests StepMossaic/StepMossaicUITests StepMossaic/StepMossaicWidget Packages/StepMossaicDomain Packages/StepMossaicHeatmap Packages/StepMossaicGlance
```

Lint Swift files:

```sh
xcrun swift-format lint --recursive --parallel --strict StepMossaic/StepMossaic StepMossaic/StepMossaicTests StepMossaic/StepMossaicUITests StepMossaic/StepMossaicWidget Packages/StepMossaicDomain Packages/StepMossaicHeatmap Packages/StepMossaicGlance
```
