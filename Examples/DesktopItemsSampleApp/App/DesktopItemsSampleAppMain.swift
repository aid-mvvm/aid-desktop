import SwiftUI
import AIDDesktop
import DesktopItemsSampleApp

@main
struct DesktopItemsSampleAppMain: App {
    @StateObject private var controller: DesktopItemsSampleController

    init() {
        _controller = StateObject(wrappedValue: try! DesktopItemsSampleController())
    }

    var body: some Scene {
        DesktopWindow("AID Items Sample") {
            DesktopItemsRootView(controller: controller)
                .desktopDeepLinks { url in
                    try? controller.openDeepLink(url)
                }
        }
        .commands {
            DesktopBackCommands(navigation: controller.navigation)
            DesktopTabCommands(workspace: controller.tabs)
        }
    }
}
