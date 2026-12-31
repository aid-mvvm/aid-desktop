import SwiftUI
import AIDDesktop
import AIDIOS
import SampleClientCoreBindings

@MainActor
public struct DesktopItemsRootView: View {
    @ObservedObject public var controller: DesktopItemsSampleController
    @ObservedObject public var adapter: ClientCoreNavigationAdapter<ItemsAppBinding, ItemsNavigationState>

    public init(controller: DesktopItemsSampleController) {
        self.controller = controller
        self.adapter = controller.adapter
    }

    public var body: some View {
        NavigationSplitView {
            DesktopItemsSidebarView(controller: controller)
        } detail: {
            DesktopItemDetailView(controller: controller, itemId: controller.activeDetailItemId)
        }
        .task {
            if controller.store.snapshot.state.listStatus == .idle {
                try? controller.loadList()
            }
        }
        .frame(minWidth: 760, minHeight: 480)
    }
}

@MainActor
public struct DesktopItemsScreenshotView: View {
    public let controller: DesktopItemsSampleController
    public let colorScheme: ColorScheme

    public init(controller: DesktopItemsSampleController, colorScheme: ColorScheme) {
        self.controller = controller
        self.colorScheme = colorScheme
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("AID Items Sample")
                    .font(.headline)
                Spacer()
            }
            .padding(12)
            .background(Color(nsColor: .controlBackgroundColor))

            Divider()

            HStack(spacing: 0) {
                DesktopItemsSidebarView(controller: controller, scrollable: false)
                    .frame(width: 320)

                Divider()

                DesktopItemDetailView(controller: controller, itemId: controller.activeDetailItemId, scrollable: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 1024, height: 680)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, colorScheme)
        .preferredColorScheme(colorScheme)
    }
}
