# DesktopItems Sample App

A macOS 13+ SwiftUI sample app built on AIDDesktop, demonstrating the items feature from the generated UniFFI bindings.

It uses `DesktopNavigation`, `DesktopWindow`, `DesktopBackCommands`, and `desktopDeepLinks` to provide window management, Back menu commands (Command-[), and deep-link handling. The UI is a `NavigationSplitView` with a sidebar listing items and a detail pane for the selected item.

## Generating bindings

Generated bindings are not committed. Generate them locally from pinned checkouts of aid-ios and aid-mvvm:

    bash scripts/generate-sample-bindings.sh --aid-ios-dir /path/to/aid-ios --aid-mvvm-dir /path/to/aid-mvvm

This produces a single generated Rust binary (`libsample_client_core`) and the Swift bindings under `.generated/sample-bindings/`, which the sample app targets link against.

## Building and testing

Build the `@main` macOS app runner:

    swift build --product DesktopItemsSampleAppRunner

Run the sample app tests:

    swift test --filter DesktopItemsSampleAppTests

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
