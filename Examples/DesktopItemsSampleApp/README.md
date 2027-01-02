# DesktopItems Sample App

A macOS 13+ SwiftUI sample app built on AIDDesktop, demonstrating the items feature from the generated UniFFI bindings.

It uses `DesktopNavigation`, `DesktopWindow`, `DesktopBackCommands`, and `desktopDeepLinks` to provide window management, Back menu commands (Command-[), and deep-link handling. The UI is a `NavigationSplitView` with a sidebar listing items and a detail pane for the selected item.

## Generating bindings

Generated bindings are not committed. Generate them locally from pinned checkouts of aid-ios and aid-mvvm:

    bash scripts/generate-sample-bindings.sh --aid-ios-dir /path/to/aid-ios --aid-mvvm-dir /path/to/aid-mvvm

This produces a single generated Rust binary (`libsample_client_core`) and the Swift bindings under `.generated/sample-bindings/`, which the sample app targets link against.

The sample bindings are generated from the aid-mvvm commit pinned in `.github/workflows/swift-ci.yml`: `207c33a69f76c899d7dfdc498fba3ef1373d9de8`.

## Building and testing

Build the `@main` macOS app runner:

    swift build --product DesktopItemsSampleAppRunner

Run the sample app tests:

    swift test --filter DesktopItemsSampleAppTests

## Demo tour

Launching the app with `--demo-tour` starts demo mode, driven by the UI test through `AID_DEMO_CONTROL_DIR`. See [Demo tour capture](../../README.md#demo-tour-capture) in the root README for how the demo tour is captured.

## Capturing screenshots

Set `AID_SCREENSHOT_DIR` to a directory to have the tests write PNG screenshots there:

    AID_SCREENSHOT_DIR=/tmp/screenshots swift test --filter DesktopItemsSampleAppTests

## Deep links

Open an item detail directly with:

    aid://items/detail?id=<item-id>

## Transport modes

The bundled sample transport simulates the backend with three modes:

- `.success` — returns sample items and item details.
- `.empty` — returns an empty item list.
- `.error` — returns a `503` response, exercising the error/retry path.

## Document-tab pattern

The sample opts into the title-bar tab strip with `.desktopTabStrip(controller.tabs)` and installs `DesktopTabCommands`.

- The pinned home tab shows the items list. Opening an item, or a deep link `aid://items/detail?id=...`, opens or focuses that item's document tab.
- `DesktopItemsTabMapping` maps the sample client-core `ItemsTabWorkspace` (`state.tabs`) onto `DesktopTabWorkspaceSnapshot`, and maps strip events back to sample events: select -> `SelectTab`, close -> `CloseTab`, reorder -> `ReorderTab`, selectNext -> `SelectNextTab`, selectPrevious -> `SelectPreviousTab`, and selectPosition -> `SelectTab` for the tab at that 1-based position. `createNewTab` is ignored because `allowsNewTab` is false; document tabs open by opening an item. The strip has no close-others event, so `CloseOtherTabs` is not produced by the strip.
- Back on a detail tab root fails with `CannotPopRoot`. Selecting the pinned home tab returns to the list.
- Command-W keeps the AID-126 behavior: it closes the active document tab; when the pinned home tab is active, or no document tabs are open, it falls through to the standard close-window action.
