import SwiftUI
import AIDDesktop
import AIDIOS
import SampleClientCoreBindings

@MainActor
public struct DesktopItemsSidebarView: View {
    @ObservedObject public var controller: DesktopItemsSampleController
    @ObservedObject public var store: ClientCoreStore<ItemsAppBinding>
    public let scrollable: Bool

    public init(controller: DesktopItemsSampleController, scrollable: Bool = true) {
        self.controller = controller
        self.store = controller.store
        self.scrollable = scrollable
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            transportControls
            Divider()
            listContent
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: controller.mode) { _ in
            try? controller.loadList()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Items")
                .font(.title.bold())
            Text("AID-MVVM macOS Sample")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var transportControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Transport Mode", selection: $controller.mode) {
                ForEach(SampleTransportMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue.capitalized).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 10) {
                Button("Reload") {
                    try? controller.loadList()
                }
                Button("Deep Link Item 2") {
                    try? controller.openDeepLink(URL(string: "aid://items/detail?id=item-2")!)
                }
            }
        }
    }

    @ViewBuilder
    private var listContent: some View {
        switch store.snapshot.state.listStatus {
        case .idle:
            VStack(alignment: .leading, spacing: 12) {
                Text("No items loaded yet.")
                    .foregroundStyle(.secondary)
                Button("Load Items") {
                    try? controller.loadList()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .loading:
            ProgressView("Loading items...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            VStack(spacing: 12) {
                Image(systemName: "tray")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("No Items")
                    .font(.headline)
                Text("Switch mode or reload to fetch sample items.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Reload") {
                    try? controller.loadList()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .error:
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Failed to Load Items")
                    .font(.headline)
                Text(store.snapshot.state.listError ?? controller.lastTransportMessage ?? "Unknown error")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    try? controller.loadList()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded:
            if scrollable {
                ScrollView {
                    itemRows
                }
            } else {
                itemRows
            }
        }
    }

    @ViewBuilder
    private var itemRows: some View {
        VStack(spacing: 8) {
            ForEach(store.snapshot.state.items, id: \.id) { item in
                let isSelected = controller.activeDetailItemId == item.id
                Button {
                    try? controller.openItem(item.id)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(isSelected ? Color(nsColor: .selectedControlColor) : Color(nsColor: .controlBackgroundColor))
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
