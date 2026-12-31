# aid-desktop

aid-desktop is the macOS SwiftUI layer for the AID-MVVM framework. It targets macOS 13 or later on Apple silicon and Intel.

The package depends on [aid-ios](https://github.com/aid-mvvm/aid-ios) at revision b97c139897b861d8c3e6e0f114ba67570f4c1437. It reuses ClientCoreStore and the SwiftUI navigation adapter around the consuming app's generated bindings. aid-desktop does not bundle a framework binary and does not regenerate bindings.

Desktop behavior covers windows, menus, keyboard shortcuts, deep links, and sheets for modals. DesktopNavigationView renders navigation through ClientCoreNavigationView. On macOS, modals are presented as sheets. The Back menu command uses Command-[ and sends the configured back event to the router. Deep links opened by the app are sent to the router through openDeepLink.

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
