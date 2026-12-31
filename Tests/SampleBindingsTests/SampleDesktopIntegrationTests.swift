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
        adapter: ClientCoreNavigationAdapter<SampleAppBinding>,
        desktop: DesktopNavigation<SampleAppBinding>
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
        try store.dispatch(.navigate(action: .presentModal(AppModalEntry(id: "helpModal", presentation: presentation))))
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

        XCTAssertEqual(store.state.navigation.root, .home)
        XCTAssertEqual(adapter.path, [.settings])
        XCTAssertEqual(store.state.navigation.path, [.settings])
    }

    func testSampleDesktopBackSendsBackEvent() throws {
        let (store, _, desktop) = try makeDesktop()

        try store.dispatch(.navigate(action: .push(route: .settings)))
        XCTAssertTrue(desktop.canGoBack)

        desktop.performBack()

        XCTAssertEqual(desktop.stack, [.home])
        XCTAssertTrue(desktop.path.isEmpty)
    }

    func testSampleDesktopBackDismissesSheet() throws {
        let (store, _, desktop) = try makeDesktop()

        try presentHelpModal(presentation: .sheet, using: store)
        XCTAssertFalse(desktop.modals.isEmpty)

        desktop.performBack()

        XCTAssertTrue(desktop.modals.isEmpty)
    }

    func testSampleDeepLinkDispatchesNavigationEvent() throws {
        let (_, _, desktop) = try makeDesktop()

        desktop.openDeepLink(URL(string: "aid://settings")!)

        XCTAssertEqual(desktop.path, [.settings])
    }

    func testSampleErrorMapsThroughReusedStore() throws {
        let (store, _, _) = try makeDesktop()

        XCTAssertThrowsError(try store.dispatch(.selectItem(id: ""))) { error in
            XCTAssertEqual(error as? ClientCoreError<SampleError>, .domain(.EmptyItemId))
        }
        XCTAssertEqual(store.state.lastError, .EmptyItemId)
    }

    func testSampleModalPresentationIsSheetOnMacOS() throws {
        let (store, _, desktop) = try makeDesktop()

        try presentHelpModal(presentation: .fullScreen, using: store)

        XCTAssertEqual(desktop.presentationStyle(at: 0), .sheet)
    }
}
