import Foundation
import XCTest
import AIDIOS
import AIDDesktop

enum DesktopRoute: Hashable, Sendable {
    case home
    case settings
    case detail
    case help
}

struct DesktopModal: ClientCoreModal {
    var stack: [DesktopRoute]
    var modalPresentation: ClientCoreModalPresentation
}

struct DesktopNavState: ClientCoreNavigationState {
    var activeStack: [DesktopRoute]
    var modals: [DesktopModal]
}

enum DesktopNavEvent: Sendable, Equatable {
    case pop
    case dismissModal
    case push(DesktopRoute)
    case present(DesktopRoute, ClientCoreModalPresentation)
    case back
    case openDeepLink(String)
    case fail
}

enum DesktopNavOutcome {
    case success
}

struct DesktopCancelEffect {
    let id: Int
}

enum DesktopNavFailure: Error, Sendable, Equatable {
    case rejected
}

struct DesktopNavSnapshot: ClientCoreSnapshot {
    var revision: Int
    var state: DesktopNavState
    var closed: Bool
}

final class DesktopMockBinding: ClientCoreBinding, @unchecked Sendable {
    typealias Event = DesktopNavEvent
    typealias State = DesktopNavState
    typealias Outcome = DesktopNavOutcome
    typealias Failure = DesktopNavFailure
    typealias Snapshot = DesktopNavSnapshot
    typealias CancelEffect = DesktopCancelEffect

    private let lock = NSLock()
    private(set) var dispatchedEvents: [DesktopNavEvent] = []
    private(set) var state: DesktopNavState
    private(set) var revision: Int = 0

    init(initialState: DesktopNavState = DesktopNavState(
        activeStack: [.home],
        modals: []
    )) {
        self.state = initialState
    }

    func initialState() -> DesktopNavState {
        state
    }

    func dispatch(_ event: DesktopNavEvent) throws -> DesktopNavOutcome {
        lock.lock()
        defer { lock.unlock() }
        dispatchedEvents.append(event)
        switch event {
        case .pop, .back:
            if !state.modals.isEmpty {
                if state.modals.last!.stack.count > 1 {
                    state.modals[state.modals.count - 1].stack.removeLast()
                    revision += 1
                } else {
                    state.modals.removeLast()
                    revision += 1
                }
            } else if state.activeStack.count > 1 {
                state.activeStack.removeLast()
                revision += 1
            }
        case .dismissModal:
            if !state.modals.isEmpty {
                state.modals.removeLast()
                revision += 1
            }
        case .push(let route):
            state.activeStack.append(route)
            revision += 1
        case .present(let route, let presentation):
            state.modals.append(DesktopModal(
                stack: [route],
                modalPresentation: presentation
            ))
            revision += 1
        case .openDeepLink:
            break
        case .fail:
            throw DesktopNavFailure.rejected
        }
        return .success
    }

    func snapshot() -> DesktopNavSnapshot {
        DesktopNavSnapshot(
            revision: revision,
            state: state,
            closed: false
        )
    }
}

@MainActor
final class DesktopNavigationTests: XCTestCase {
    private func makeStore(
        activeStack: [DesktopRoute] = [.home],
        modals: [DesktopModal] = []
    ) -> (DesktopMockBinding, ClientCoreStore<DesktopMockBinding>) {
        let binding = DesktopMockBinding(initialState: DesktopNavState(
            activeStack: activeStack,
            modals: modals
        ))
        let store = ClientCoreStore(
            binding: binding,
            initialState: DesktopNavState(
                activeStack: activeStack,
                modals: modals
            )
        )
        return (binding, store)
    }

    private func makeAdapter(
        store: ClientCoreStore<DesktopMockBinding>
    ) -> ClientCoreNavigationAdapter<DesktopMockBinding, DesktopNavState> {
        ClientCoreNavigationAdapter(
            store: store,
            popEvent: .pop,
            dismissModalEvent: .dismissModal
        )
    }

    private func makeNavigation(
        store: ClientCoreStore<DesktopMockBinding>,
        adapter: ClientCoreNavigationAdapter<DesktopMockBinding, DesktopNavState>,
        backEvent: DesktopNavEvent = .back
    ) -> DesktopNavigation<DesktopMockBinding, DesktopNavState> {
        DesktopNavigation(
            store: store,
            adapter: adapter,
            backEvent: backEvent,
            deepLinkEvent: { _ in .openDeepLink("aid://settings") }
        )
    }

    func testStateUpdatesThroughReusedStore() throws {
        let (_, store) = makeStore()
        try store.dispatch(.push(.settings))
        XCTAssertEqual(store.state.activeStack, [.home, .settings])
    }

    func testBackActionDispatchesBackEvent() throws {
        let (binding, store) = makeStore(activeStack: [.home, .settings])
        let adapter = makeAdapter(store: store)
        let navigation = makeNavigation(store: store, adapter: adapter)
        XCTAssertTrue(navigation.canGoBack)
        try navigation.performBack()
        XCTAssertTrue(binding.dispatchedEvents.contains(.back))
        XCTAssertEqual(adapter.navigationState.activeStack, [.home])
        XCTAssertFalse(navigation.canGoBack)
    }

    func testBackActionAtRootDoesNotChangeStack() throws {
        let (binding, store) = makeStore(activeStack: [.home])
        let adapter = makeAdapter(store: store)
        let navigation = makeNavigation(store: store, adapter: adapter)
        XCTAssertFalse(navigation.canGoBack)
        try navigation.performBack()
        XCTAssertTrue(binding.dispatchedEvents.contains(.back))
        XCTAssertEqual(adapter.navigationState.activeStack, [.home])
    }

    func testBackActionDismissesModal() throws {
        let modal = DesktopModal(
            stack: [.help],
            modalPresentation: .fullScreen
        )
        let (binding, store) = makeStore(modals: [modal])
        let adapter = makeAdapter(store: store)
        let navigation = makeNavigation(store: store, adapter: adapter)
        XCTAssertTrue(navigation.canGoBack)
        try navigation.performBack()
        XCTAssertTrue(binding.dispatchedEvents.contains(.back))
        XCTAssertTrue(adapter.navigationState.modals.isEmpty)
    }

    func testDeepLinkDispatchesMappedEvent() throws {
        let (_, store) = makeStore()
        let adapter = makeAdapter(store: store)
        let navigation = makeNavigation(store: store, adapter: adapter)
        try navigation.openDeepLink(URL(string: "aid://settings")!)
        XCTAssertTrue(store.dispatchedEvents.contains(.openDeepLink("aid://settings")))
    }

    func testNavigationAdapterRendersPushedPath() throws {
        let (_, store) = makeStore()
        let adapter = makeAdapter(store: store)
        try store.dispatch(.push(.settings))
        XCTAssertEqual(adapter.rootRoute, .home)
        XCTAssertEqual(adapter.path, [.settings])
    }

    func testModalUsesSheetPresentationOnMacOS() throws {
        let (_, store) = makeStore()
        let adapter = makeAdapter(store: store)
        try store.dispatch(.present(.help, .fullScreen))
        XCTAssertEqual(adapter.presentationStyle(at: 0), .sheet)
    }

    func testFailedBackRecordsErrorThroughReusedStore() throws {
        let (_, store) = makeStore(activeStack: [.home, .settings])
        let adapter = makeAdapter(store: store)
        let navigation = makeNavigation(
            store: store,
            adapter: adapter,
            backEvent: .fail
        )
        XCTAssertThrowsError(try navigation.performBack())
        XCTAssertEqual(store.lastError, .domain(.rejected))
    }

    func testEventsAreRecordedForPush() throws {
        let (binding, store) = makeStore()
        try store.dispatch(.push(.settings))
        XCTAssertTrue(binding.dispatchedEvents.contains(.push(.settings)))
    }
}
