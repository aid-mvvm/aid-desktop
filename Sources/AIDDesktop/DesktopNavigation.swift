import Foundation
import AIDIOS

@MainActor
public final class DesktopNavigation<StoreBinding: ClientCoreBinding, Navigation: ClientCoreNavigationState> {
    public let store: ClientCoreStore<StoreBinding>
    public let adapter: ClientCoreNavigationAdapter<StoreBinding, Navigation>
    private let backEvent: StoreBinding.Event
    private let deepLinkEvent: (URL) -> StoreBinding.Event

    public init(
        store: ClientCoreStore<StoreBinding>,
        adapter: ClientCoreNavigationAdapter<StoreBinding, Navigation>,
        backEvent: StoreBinding.Event,
        deepLinkEvent: @escaping (URL) -> StoreBinding.Event
    ) {
        self.store = store
        self.adapter = adapter
        self.backEvent = backEvent
        self.deepLinkEvent = deepLinkEvent
    }

    @discardableResult
    public func performBack() throws -> StoreBinding.DispatchOutcome {
        try store.dispatch(backEvent)
    }

    @discardableResult
    public func openDeepLink(_ url: URL) throws -> StoreBinding.DispatchOutcome {
        try store.dispatch(deepLinkEvent(url))
    }

    public var canGoBack: Bool {
        !adapter.modals.isEmpty || !adapter.path.isEmpty
    }
}
