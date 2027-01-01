# aid-desktop

aid-desktop is the macOS SwiftUI layer for the AID-MVVM framework. It targets macOS 13 or later on Apple silicon and Intel.

The package depends on [aid-ios](https://github.com/aid-mvvm/aid-ios) at revision b97c139897b861d8c3e6e0f114ba67570f4c1437. It reuses ClientCoreStore and the SwiftUI navigation adapter around the consuming app's generated bindings. aid-desktop does not bundle a framework binary and does not regenerate bindings.

Desktop behavior covers windows, menus, keyboard shortcuts, deep links, and sheets for modals. DesktopNavigationView renders navigation through ClientCoreNavigationView. On macOS, modals are presented as sheets. The Back menu command uses Command-[ and sends the configured back event to the router. Deep links opened by the app are sent to the router through openDeepLink.

## Title-bar tab strip

Apps opt in to the title-bar tab strip. Single-window apps that do not use the tab strip keep working unchanged.

The strip is SwiftUI for macOS 13 or later and does not use native `NSWindow` tabbing. It renders a snapshot supplied by the app: a pinned home tab, document tabs with titles and close buttons, and the active tab highlighted. The snapshot type is owned by aid-desktop, so the wrapper does not depend on a router document-tab API. The app maps its own tab workspace snapshot into this model.

The pinned home tab cannot be closed and stays first. Document tabs can be dragged to reorder. Overflow scrolls horizontally.

Every interaction sends an event through the app-provided handler. The view does not keep navigation state of its own. The app updates the snapshot after the core handles the event.

Place the strip in the title bar with the `desktopTabStrip` modifier, or use `DesktopTabStrip` directly. `DesktopTabContainer` shows the active tab content. Each tab's content should render its own navigation stack with `DesktopNavigationView`.

The [DesktopItems sample](Examples/DesktopItemsSampleApp/README.md) shows this mapping in practice: it maps its client-core tab workspace onto `DesktopTabWorkspaceSnapshot` and maps strip events back to sample events.

Keyboard shortcuts, installed via `DesktopTabCommands`:

| Shortcut | Behavior |
| --- | --- |
| Command-T | New tab, when the app allows it |
| Command-W | With the tab strip enabled, closes the active document tab. When the active tab is the pinned home tab, or no document tabs are open, closes the window using the standard macOS close-window action. Apps that do not opt in to the tab strip keep the standard macOS Command-W, which closes the window. |
| Control-Tab and Control-Shift-Tab | Next and previous tab |
| Command-Shift-] and Command-Shift-[ | Next and previous tab |
| Command-1 through Command-9 | Select a tab by position |

Command-W closes the active document tab only when the tab strip is enabled and a document tab is active. If the pinned home tab is active or no document tabs are open, Command-W falls back to the standard macOS close-window action, and apps without the tab strip keep the standard macOS Command-W window-close behavior.

Command-[ back stays `DesktopBackCommands`; pass the active tab's `DesktopNavigation` so back acts on the active tab.

Tests are in `Tests/AIDDesktopTests` and run with `swift test`.

## Development

These commands require Xcode on macOS:

    swift build
    swift test

To build a universal binary for Apple silicon and Intel:

    swift build --arch arm64 --arch x86_64

### Local aid-ios checkout

By default the package resolves the pinned aid-ios revision. For local development, point AID_IOS_PATH at a checkout whose directory name is aid-ios:

    AID_IOS_PATH=/path/to/aid-ios swift build

You can also use SwiftPM's edit mode:

    swift package edit aid-ios --path /path/to/aid-ios

### Sample integration tests

Sample bindings are generated from aid-mvvm and are not committed. Check out aid-ios at the pinned revision and aid-mvvm, then:

    bash scripts/generate-sample-bindings.sh --aid-ios-dir /path/to/aid-ios --aid-mvvm-dir /path/to/aid-mvvm
    swift test --filter SampleBindingsTests

## DesktopItems sample app

A macOS 13+ SwiftUI sample app built on AIDDesktop is available in [`Examples/DesktopItemsSampleApp`](Examples/DesktopItemsSampleApp/README.md). It uses `DesktopNavigation`, `DesktopWindow`, `DesktopBackCommands`, and `desktopDeepLinks` with a `NavigationSplitView` over the items feature's UniFFI bindings.

After generating sample bindings (see [Sample integration tests](#sample-integration-tests)), build and test it with:

    swift build --product DesktopItemsSampleAppRunner
    swift test --filter DesktopItemsSampleAppTests

## Continuous integration

The Swift CI workflow runs on pull requests and pushes to main on a GitHub-hosted macOS runner. It builds and tests the desktop wrapper, builds universal binaries, and generates sample bindings from pinned aid-ios and aid-mvvm revisions.

## Contributing

We welcome contributions! Please see our [Contributing Guide](docs/CONTRIBUTING.md) for details on how to get started.

## License

[MIT License](LICENSE)
