import SwiftUI
import AIDIOS

@MainActor
public struct DesktopNavigationView<StoreBinding: ClientCoreBinding, Navigation: ClientCoreNavigationState, Root: View, Destination: View>: View {
    private let store: ClientCoreStore<StoreBinding>
    private let adapter: ClientCoreNavigationAdapter<StoreBinding, Navigation>
    private let root: (Navigation.Route) -> Root
    private let destination: (Navigation.Route) -> Destination

    public init(
        store: ClientCoreStore<StoreBinding>,
        adapter: ClientCoreNavigationAdapter<StoreBinding, Navigation>,
        root: @escaping (Navigation.Route) -> Root,
        destination: @escaping (Navigation.Route) -> Destination
    ) {
        self.store = store
        self.adapter = adapter
        self.root = root
        self.destination = destination
    }

    public var body: some View {
        ClientCoreNavigationView(
            store: store,
            adapter: adapter,
            root: root,
            destination: destination
        )
    }
}
