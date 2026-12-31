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

    @Published public var mode: SampleTransportMode = .success
    @Published public var lastTransportMessage: String?

    private let binding: ItemsAppBinding
    private let transport: BundledSampleTransport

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
    }

    public func openItem(_ itemId: String, executeEffects: Bool = true) throws {
        let outcome = try store.dispatch(.openItem(itemId: itemId))
        if executeEffects {
            self.executeEffects(outcome.effects)
        }
    }

    public func retryDetail(_ itemId: String, executeEffects: Bool = true) throws {
        let outcome = try store.dispatch(.loadDetail(itemId: itemId))
        if executeEffects {
            self.executeEffects(outcome.effects)
        }
    }

    public func goBack() {
        _ = try? navigation.performBack()
    }

    public func openDeepLink(_ url: URL, executeEffects: Bool = true) throws {
        let outcome = try navigation.openDeepLink(url)
        if executeEffects {
            self.executeEffects(outcome.effects)
        }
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
            default:
                break
            }
        }
    }

    public func close() -> [SampleClientCoreBindings.CancelEffect] {
        store.close()
    }

    public var activeDetailItemId: String? {
        guard let last = adapter.path.last else {
            return nil
        }
        switch last {
        case .detail(let id):
            return id
        case .list:
            return nil
        }
    }
}
