import Combine
import Foundation
import AIDDesktop
import AIDIOS
import SampleClientCoreBindings

@MainActor
public final class DesktopItemsSampleController: ObservableObject {
    public let store: ClientCoreStore<ItemsAppBinding>
    public let adapter: ClientCoreNavigationAdapter<ItemsAppBinding, ItemsNavigationState>
    public let navigation: DesktopNavigation<ItemsAppBinding, ItemsNavigationState>
    public var tabs: DesktopTabWorkspace

    @Published public var mode: SampleTransportMode = .success
    @Published public var lastTransportMessage: String?

    private let binding: ItemsAppBinding
    private let transport: BundledSampleTransport
    private let tabEventForwarder: TabEventForwarder

    private final class TabEventForwarder {
        var handler: ((DesktopTabWorkspaceEvent) -> Void)?

        func handle(_ event: DesktopTabWorkspaceEvent) {
            handler?(event)
        }
    }

    public init(
        config: SampleConfig = SampleConfig(apiBaseUrl: "https://example.invalid", environment: "sample", maxItems: 50),
        transport: BundledSampleTransport = BundledSampleTransport(),
        mode: SampleTransportMode = .success
    ) throws {
        let app = try ItemsApp(config: config)
        let binding = ItemsAppBinding(app: app)
        let store = ClientCoreStore(binding: binding)
        let adapter = ClientCoreNavigationAdapter(
            store: store,
            navigation: { $0.navigation },
            popEvent: .navigate(action: .pop),
            dismissModalEvent: .navigate(action: .dismissModal)
        )
        let navigation = DesktopNavigation(
            store: store,
            adapter: adapter,
            backEvent: .back,
            deepLinkEvent: { url in
                .openDeepLink(url: DesktopItemsSampleController.normalizeDeepLink(url))
            }
        )
        self.binding = binding
        self.transport = transport
        self.store = store
        self.adapter = adapter
        self.navigation = navigation
        self.mode = mode
        // Create the workspace without capturing `self`: forward events
        // through a forwarder object, and install the `self`-capturing
        // handler (weakly) only after all stored properties are set.
        let forwarder = TabEventForwarder()
        self.tabEventForwarder = forwarder
        self.tabs = DesktopTabWorkspace(
            snapshot: DesktopItemsTabMapping.snapshot(from: store.state.tabs),
            eventHandler: { event in
                forwarder.handle(event)
            }
        )
        forwarder.handler = { [weak self] stripEvent in
            self?.handleTabWorkspaceEvent(stripEvent)
        }
    }

    private func handleTabWorkspaceEvent(_ stripEvent: DesktopTabWorkspaceEvent) {
        guard let event = DesktopItemsTabMapping.event(for: stripEvent, in: store.state.tabs) else {
            return
        }
        guard let outcome = try? store.dispatch(event) else {
            refreshTabSnapshot()
            return
        }
        executeEffects(outcome.effects)
        refreshTabSnapshot()
    }

    public func refreshTabSnapshot() {
        tabs.update(snapshot: DesktopItemsTabMapping.snapshot(from: store.state.tabs))
    }

    public func selectTab(_ tabId: String) {
        guard let outcome = try? store.dispatch(.selectTab(tabId: TabId(value: tabId))) else {
            refreshTabSnapshot()
            return
        }
        executeEffects(outcome.effects)
        refreshTabSnapshot()
    }

    public func closeTab(_ tabId: String) {
        guard let outcome = try? store.dispatch(.closeTab(tabId: TabId(value: tabId))) else {
            refreshTabSnapshot()
            return
        }
        executeEffects(outcome.effects)
        refreshTabSnapshot()
    }

    public func selectHomeTab() {
        selectTab("home")
    }

    public static func normalizeDeepLink(_ url: URL) -> String {
        guard url.scheme == "aid", url.host == "items" else {
            return url.absoluteString
        }
        var result = "https://example.com/items" + url.path
        if let query = url.query, !query.isEmpty {
            result += "?" + query
        }
        return result
    }

    public func loadList(executeEffects: Bool = true) throws {
        let outcome = try store.dispatch(.loadList)
        if executeEffects {
            self.executeEffects(outcome.effects)
        }
        refreshTabSnapshot()
    }

    public func openItem(_ itemId: String, executeEffects: Bool = true) throws {
        let outcome = try store.dispatch(.openItem(itemId: itemId))
        if executeEffects {
            self.executeEffects(outcome.effects)
        }
        refreshTabSnapshot()
    }

    public func retryDetail(_ itemId: String, executeEffects: Bool = true) throws {
        let outcome = try store.dispatch(.loadDetail(itemId: itemId))
        if executeEffects {
            self.executeEffects(outcome.effects)
        }
        refreshTabSnapshot()
    }

    public func goBack() {
        _ = try? navigation.performBack()
        refreshTabSnapshot()
    }

    public func openDeepLink(_ url: URL, executeEffects: Bool = true) throws {
        let outcome = try navigation.openDeepLink(url)
        if executeEffects {
            self.executeEffects(outcome.effects)
        }
        refreshTabSnapshot()
    }

    public func executeEffects(_ effects: [ItemsEffect]) {
        for effect in effects {
            switch effect {
            case .fetchList(let effectId, let request):
                let response = transport.execute(request, mode: mode)
                if (200..<300).contains(response.status) {
                    _ = try? binding.submitApiResponse(effectId: effectId, response: response)
                } else {
                    let message = "Request failed with status \(response.status)"
                    lastTransportMessage = message
                    _ = try? binding.submitEffectResult(
                        effectId: effectId,
                        event: .listLoadFailed(message: message)
                    )
                }
                store.refreshSnapshot()
                refreshTabSnapshot()
            case .fetchDetail(let effectId, let itemId, let request):
                let response = transport.execute(request, mode: mode)
                if (200..<300).contains(response.status) {
                    _ = try? binding.submitApiResponse(effectId: effectId, response: response)
                } else {
                    let message = "Request failed with status \(response.status)"
                    lastTransportMessage = message
                    _ = try? binding.submitEffectResult(
                        effectId: effectId,
                        event: .detailLoadFailed(itemId: itemId, message: message)
                    )
                }
                store.refreshSnapshot()
                refreshTabSnapshot()
            default:
                break
            }
        }
        refreshTabSnapshot()
    }

    public func close() -> [SampleClientCoreBindings.CancelEffect] {
        store.close()
    }

    public var activeDetailItemId: String? {
        guard let activeTabId = store.state.tabs.activeTab else {
            return nil
        }
        guard let tab = store.state.tabs.tabs.first(where: { $0.id == activeTabId }) else {
            return nil
        }
        if tab.pinned {
            return nil
        }
        if case .detail(let itemId) = tab.navigation.currentRoute {
            return itemId
        }
        let raw = tab.id.value
        if raw.hasPrefix("item:") {
            let suffix = String(raw.dropFirst("item:".count))
            return suffix.isEmpty ? nil : suffix
        }
        return nil
    }
}
