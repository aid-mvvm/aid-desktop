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
            if controller.demoTour == nil {
                transportControls
                Divider()
            }
            listContent
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("demo.items.list")
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: controller.mode) { _ in
            try? controller.loadList()
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Items")
                    .font(.title.bold())
                Text("AID-MVVM macOS Sample")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if case .loaded = store.state.list {
                Button("Reload") {
                    try? controller.loadList()
                }
                .accessibilityIdentifier("demo.items.refresh")
                .accessibilityLabel("Reload")
            }
        }
    }

    private var transportControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(SampleTransportMode.allCases, id: \.self) { mode in
                    let isSelected = controller.mode == mode
                    Button {
                        controller.mode = mode
                        try? controller.loadList()
                    } label: {
                        Text(mode.rawValue.capitalized)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 0.5)
            )

            HStack(spacing: 10) {
                Button("Reload") {
                    try? controller.loadList()
                }
                .accessibilityIdentifier("demo.items.refresh")
                .accessibilityLabel("Reload")
                if controller.demoTour == nil {
                    Button("Deep Link Item 2") {
                        try? controller.openDeepLink(URL(string: "aid://items/detail?id=item-2")!)
                    }
                    .accessibilityLabel("Deep Link Item 2")
                }
            }
        }
    }

    @ViewBuilder
    private var listContent: some View {
        switch store.state.list {
        case .idle:
            VStack(alignment: .leading, spacing: 12) {
                Text("No items loaded yet.")
                    .foregroundStyle(.secondary)
                Button("Load Items") {
                    try? controller.loadList()
                }
                .accessibilityIdentifier("demo.items.refresh")
                .accessibilityLabel("Load Items")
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
                .accessibilityIdentifier("demo.items.refresh")
                .accessibilityLabel("Reload")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .error(let message):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Failed to Load Items")
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    try? controller.loadList()
                }
                .accessibilityIdentifier("demo.items.retry")
                .accessibilityLabel("Retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let items):
            if scrollable {
                ScrollView {
                    itemRows(items: items)
                }
            } else {
                itemRows(items: items)
            }
        }
    }

    @ViewBuilder
    private func itemRows(items: [ItemSummary]) -> some View {
        VStack(spacing: 8) {
            ForEach(items, id: \.id) { item in
                let isSelected = controller.activeDetailItemId == Optional(item.id)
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
                .accessibilityIdentifier("demo.items.item.\(item.id)")
                .accessibilityLabel(item.title)
            }
        }
    }
}
