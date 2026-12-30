# Step Mossaic

Step Mossaic is an iPhone app that visualizes daily walking rhythm with a heatmap and monthly marimo-like artifacts. It reads step counts from Apple Health and keeps its data on the device.

## Structure

```text
StepMossaic/
  StepMossaic/           App: SwiftUI screens, HealthKit and SwiftData access
  StepMossaicWidget/     Home Screen widget extension
  StepMossaicTests/      App unit tests
  StepMossaicUITests/    UI tests

Packages/
  StepMossaicDomain/     Domain logic and the protocols the app implements
  StepMossaicHeatmap/    Heatmap colors and weekday-aligned layout
  StepMossaicGlance/     Data shown outside the app: storage and timeline decisions

docs/                    Website and privacy policy
store/                   App Store listing and screenshots
```

## Architecture

The app is organized as MVVM with a layered dependency direction:

```text
Presentation -> Domain <- Data
```

- `StepMossaicDomain` does not depend on SwiftUI, SwiftData, UIKit, or HealthKit. The
  app's `Data` layer implements its protocols with HealthKit and SwiftData.
- `StepMossaicHeatmap` depends on `StepMossaicDomain` and SwiftUI. It decides how a
  heatmap reads; deriving levels from steps stays in the domain.
- `StepMossaicGlance` depends on `StepMossaicDomain` and Foundation only, so it runs in
  tests without WidgetKit.
- `AppEnvironment` is the composition root, where the app's stores, sync, and view
  models are created.
- After a sync, the app publishes data and a rendered marimo image to an App Group
  through `StepMossaicGlance`. The widget only reads them. It never queries HealthKit or
  draws a marimo, which would come close to the memory limit of an extension.

## Development

Requirements:

- Xcode 26 or later (CI uses the version set in [swift.yml](./.github/workflows/swift.yml))
- [just](https://github.com/casey/just) and [xcbeautify](https://github.com/cpisciotta/xcbeautify)
- [lefthook](https://github.com/evilmartians/lefthook) (optional): run `lefthook install`
  to lint staged files before each commit

Format, lint, build, and test commands are defined in the [justfile](./justfile). Run
`just --list` to see them.

Package tests run on macOS without a simulator. `test-app` and `test-ui` use an iPhone 17
simulator unless given another destination:

```sh
just test-app "id=<SIMULATOR-UDID>"
```

UI tests are slower because they launch the app, so CI runs them only when triggered
manually.
