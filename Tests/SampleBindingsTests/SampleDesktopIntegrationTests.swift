import Foundation
import XCTest
import AIDIOS
import AIDDesktop
import SampleClientCoreBindings

extension AppModalEntry: ClientCoreModal {
    public var modalPresentation: ClientCoreModalPresentation {
        switch presentation {
        case .sheet:
            return .sheet
        case .fullScreen:
            return .fullScreen
        }
    }
}

extension AppNavigationState: ClientCoreNavigationState {
    public typealias Route = SampleRoute
    public typealias Modal = AppModalEntry
}

@MainActor
final class SampleDesktopIntegrationTests: XCTestCase {
    private func makeConfig() -> SampleConfig {
        SampleConfig(apiBaseUrl: "https://example.invalid", environment: "test", maxItems: 50)
    }

    private func makeDesktop() throws -> (
        store: ClientCoreStore<SampleAppBinding>,
        adapter: ClientCoreNavigationAdapter<SampleAppBinding, AppNavigationState>,
        desktop: DesktopNavigation<SampleAppBinding, AppNavigationState>
    ) {
        let store = ClientCoreStore(binding: SampleAppBinding(app: try SampleApp(config: makeConfig())))
        let adapter = ClientCoreNavigationAdapter(
            store: store,
            navigation: { $0.navigation },
            popEvent: .navigate(action: .pop),
            dismissModalEvent: .navigate(action: .dismissModal)
        )
        let desktop = DesktopNavigation(
            store: store,
            adapter: adapter,
            backEvent: .navigate(action: .back),
            deepLinkEvent: { _ in .navigate(action: .push(route: .settings)) }
        )
        return (store: store, adapter: adapter, desktop: desktop)
    }

    private func presentHelpModal(
        presentation: AppModalEntry.Presentation,
        using store: ClientCoreStore<SampleAppBinding>
    ) throws {
        try store.dispatch(.navigate(action: .presentModal(route: .helpModal, presentation: presentation)))
    }

    func testSampleStateUpdatesThroughReusedStore() throws {
        let (store, _, _) = try makeDesktop()

        try store.dispatch(.loadItems)
        XCTAssertTrue(store.state.loading)

        try store.dispatch(.itemsLoaded(items: [
            CatalogItem(id: "item-1", title: "First", completed: false)
        ]))

        XCTAssertEqual(store.state.items.count, 1)
        XCTAssertEqual(store.state.items.first?.id, "item-1")
        XCTAssertEqual(store.state.items.first?.title, "First")
    }

    func testSamplePushRendersThroughReusedAdapter() throws {
        let (store, adapter, _) = try makeDesktop()

        try store.dispatch(.navigate(action: .push(route: .settings)))

        XCTAssertEqual(adapter.rootRoute, .home)
        XCTAssertEqual(adapter.path, [.settings])
        XCTAssertEqual(adapter.navigationState.activeStack, [.home, .settings])
    }

    func testSampleDesktopBackSendsBackEvent() throws {
        let (store, adapter, desktop) = try makeDesktop()

        try store.dispatch(.navigate(action: .push(route: .settings)))
        XCTAssertTrue(desktop.canGoBack)

        try desktop.performBack()

        XCTAssertEqual(adapter.navigationState.activeStack, [.home])
        XCTAssertTrue(adapter.path.isEmpty)
    }

    func testSampleDesktopBackDismissesSheet() throws {
        let (store, adapter, desktop) = try makeDesktop()

        try presentHelpModal(presentation: .sheet, using: store)
        XCTAssertFalse(adapter.modals.isEmpty)

        try desktop.performBack()

        XCTAssertTrue(adapter.modals.isEmpty)
    }

    func testSampleDeepLinkDispatchesNavigationEvent() throws {
        let (_, adapter, desktop) = try makeDesktop()

        try desktop.openDeepLink(URL(string: "aid://settings")!)

        XCTAssertEqual(adapter.path, [.settings])
    }

    func testSampleErrorMapsThroughReusedStore() throws {
        let (store, _, _) = try makeDesktop()

        XCTAssertThrowsError(try store.dispatch(.selectItem(itemId: ""))) { error in
            XCTAssertEqual(error as? ClientCoreError<SampleError>, .domain(.EmptyItemId))
        }
        XCTAssertEqual(store.lastError, .domain(.EmptyItemId))
    }

    func testSampleModalPresentationIsSheetOnMacOS() throws {
        let (store, adapter, _) = try makeDesktop()

        try presentHelpModal(presentation: .fullScreen, using: store)

        XCTAssertEqual(adapter.presentationStyle(at: 0), .sheet)
    }
}
