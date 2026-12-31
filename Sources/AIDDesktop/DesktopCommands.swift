import SwiftUI
import AIDIOS

@MainActor
public struct DesktopBackCommands<StoreBinding: ClientCoreBinding, Navigation: ClientCoreNavigationState>: Commands {
    private let navigation: DesktopNavigation<StoreBinding, Navigation>

    public init(navigation: DesktopNavigation<StoreBinding, Navigation>) {
        self.navigation = navigation
    }

    public var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button("Back") {
                _ = try? navigation.performBack()
            }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!navigation.canGoBack)
        }
    }
}
