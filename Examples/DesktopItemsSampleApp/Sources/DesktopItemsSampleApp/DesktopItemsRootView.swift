import SwiftUI
import AIDDesktop
import AIDIOS
import SampleClientCoreBindings

@MainActor
public struct DesktopItemsRootView: View {
    @ObservedObject public var controller: DesktopItemsSampleController
    @ObservedObject public var adapter: ClientCoreNavigationAdapter<ItemsAppBinding, ItemsNavigationState>
    @ObservedObject private var store: ClientCoreStore<ItemsAppBinding>

    public init(controller: DesktopItemsSampleController) {
        self.controller = controller
        self.adapter = controller.adapter
        _store = ObservedObject(wrappedValue: controller.store)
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
            if controller.demoTour == nil, case .idle = controller.store.state.list {
                try? controller.loadList()
            }
        }
        .sheet(
            isPresented: Binding(
                get: { !controller.adapter.modals.isEmpty },
                set: { isPresented in
                    if !isPresented {
                        controller.dismissDemoModal()
                    }
                }
            )
        ) {
            VStack(spacing: 0) {
                HStack {
                    Text("Items")
                        .font(.title.bold())
                    Spacer()
                    Button("Done") {
                        controller.dismissDemoModal()
                    }
                    .accessibilityIdentifier("demo.modal.dismiss")
                    .accessibilityLabel("Done")
                }
                .padding(16)
                Divider()
                DesktopItemsSidebarView(controller: controller)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("demo.modal")
        }
        .desktopTabStrip(controller.tabs)
        .frame(minWidth: 760, minHeight: 480)
    }
}

@MainActor
extension DesktopItemsSampleController {
    func dismissDemoModal() {
        if let demoTour {
            _ = try? demoTour.performUIEvent(.navigate(action: .dismissModal))
            refreshTabSnapshot()
            return
        }
        _ = try? store.dispatch(.navigate(action: .dismissModal))
        refreshTabSnapshot()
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

            // Screenshot-only tab row: ImageRenderer does not draw the
            // contents of the horizontal ScrollView inside
            // DesktopTabStrip, so draw the same snapshot directly
            // without a ScrollView.
            HStack(spacing: 4) {
                ForEach(controller.tabs.snapshot.tabs, id: \.identifier) { item in
                    let isActive = controller.tabs.snapshot.activeTabID == item.identifier
                    HStack(spacing: 6) {
                        Text(item.title)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        if !item.isPinnedHome {
                            Image(systemName: "xmark")
                                .font(.caption2)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        isActive ? Color.accentColor.opacity(0.18) : Color.clear,
                        in: Capsule()
                    )
                    .foregroundStyle(isActive ? Color.accentColor : .primary)
                }

                if controller.tabs.snapshot.allowsNewTab {
                    Image(systemName: "plus")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, maxHeight: 32, alignment: .leading)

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
