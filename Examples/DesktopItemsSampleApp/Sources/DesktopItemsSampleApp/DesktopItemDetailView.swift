import SwiftUI
import AIDDesktop
import AIDIOS
import SampleClientCoreBindings

@MainActor
public struct DesktopItemDetailView: View {
    @ObservedObject public var controller: DesktopItemsSampleController
    @ObservedObject public var store: ClientCoreStore<ItemsAppBinding>
    public let itemId: String?
    public let scrollable: Bool

    public init(controller: DesktopItemsSampleController, itemId: String?, scrollable: Bool = true) {
        self.controller = controller
        self.store = controller.store
        self.itemId = itemId
        self.scrollable = scrollable
    }

    public var body: some View {
        if let itemId {
            VStack(alignment: .leading, spacing: 0) {
                headerBar(itemId: itemId)
                Divider()
                detailContent(itemId: itemId)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        } else {
            VStack(spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Select an Item")
                    .font(.title2.bold())
                Text("Choose an item from the sidebar or open an aid://items/detail?id=... deep link.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    private func headerBar(itemId: String) -> some View {
        HStack(spacing: 12) {
            Button("Back") {
                controller.goBack()
            }
            .disabled(!controller.navigation.canGoBack)

            Text(itemId)
                .font(.caption.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
        }
        .padding(12)
    }

    @ViewBuilder
    private func detailContent(itemId: String) -> some View {
        switch store.snapshot.state.detailStatus {
        case .idle, .loading:
            ProgressView("Loading item details...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .error:
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Failed to Load Detail")
                    .font(.headline)
                Text(store.snapshot.state.detailError ?? controller.lastTransportMessage ?? "Unknown error")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    try? controller.retryDetail(itemId)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            VStack(spacing: 12) {
                Text("Item not found")
                    .font(.headline)
                Button("Back") {
                    controller.goBack()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded:
            if let item = store.snapshot.state.selectedItem {
                if scrollable {
                    ScrollView {
                        loadedContent(item: item)
                    }
                } else {
                    loadedContent(item: item)
                }
            } else {
                VStack(spacing: 12) {
                    Text("Item not found")
                        .font(.headline)
                    Button("Back") {
                        controller.goBack()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func loadedContent(item: ItemsItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.title)
                .font(.title2.bold())
            Text(item.subtitle)
                .font(.headline)
                .foregroundStyle(.secondary)
            Divider()
            Text(item.body)
                .font(.body)
            VStack(alignment: .leading, spacing: 4) {
                Text("Active Route")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Text("aid://items/detail?id=\(item.id)")
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
