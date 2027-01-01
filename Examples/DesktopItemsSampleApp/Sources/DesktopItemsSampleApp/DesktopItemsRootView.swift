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
        DesktopTabContainer(workspace: controller.tabs) { activeItem in
            if activeItem.isPinnedHome {
                DesktopItemsSidebarView(controller: controller)
            } else {
                let itemId: String? = {
                    let raw = activeItem.identifier.rawValue
                    if raw.hasPrefix("item:") {
                        let suffix = String(raw.dropFirst("item:".count))
                        return suffix.isEmpty ? controller.activeDetailItemId : suffix
                    }
                    return controller.activeDetailItemId
                }()
                DesktopItemDetailView(controller: controller, itemId: itemId)
            }
        }
        .task {
            if case .idle = controller.store.state.list {
                try? controller.loadList()
            }
        }
        .desktopTabStrip(controller.tabs)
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

            DesktopTabStrip(workspace: controller.tabs)

            Divider()

            DesktopTabContainer(workspace: controller.tabs) { activeItem in
                if activeItem.isPinnedHome {
                    DesktopItemsSidebarView(controller: controller, scrollable: false)
                        .frame(width: 320, alignment: .topLeading)
                } else {
                    let itemId: String? = {
                        let raw = activeItem.identifier.rawValue
                        if raw.hasPrefix("item:") {
                            let suffix = String(raw.dropFirst("item:".count))
                            return suffix.isEmpty ? controller.activeDetailItemId : suffix
                        }
                        return controller.activeDetailItemId
                    }()
                    DesktopItemDetailView(controller: controller, itemId: itemId, scrollable: false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 1024, height: 680)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, colorScheme)
        .preferredColorScheme(colorScheme)
    }
}
