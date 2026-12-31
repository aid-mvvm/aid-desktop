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

struct DesktopModal: ClientCoreModal, Sendable, Equatable {
    typealias Route = DesktopRoute

    var stack: [DesktopRoute]
    var modalPresentation: ClientCoreModalPresentation
}

struct DesktopNavState: ClientCoreNavigationState, Sendable, Equatable {
    typealias Route = DesktopRoute
    typealias Modal = DesktopModal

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

enum DesktopNavOutcome: Sendable, Equatable {
    case success
}

struct DesktopCancelEffect: Sendable, Equatable {
    let id: Int
}

enum DesktopNavFailure: Error, Sendable, Equatable {
    case rejected
}

struct DesktopNavSnapshot: ClientCoreSnapshot, Sendable, Equatable {
    var revision: Int
    var state: DesktopNavState
    var closed: Bool
}

final class DesktopMockBinding: ClientCoreBinding, @unchecked Sendable {
    typealias Event = DesktopNavEvent
    typealias State = DesktopNavState
    typealias DispatchOutcome = DesktopNavOutcome
    typealias ObserverToken = Int
    typealias CancelEffect = DesktopCancelEffect
    typealias Failure = DesktopNavFailure
    typealias Snapshot = DesktopNavSnapshot

    private let lock = NSLock()
    private var _dispatchedEvents: [DesktopNavEvent] = []
    private(set) var state: DesktopNavState
    private(set) var revision: Int = 0
    private var observers: [Int: @Sendable (DesktopNavSnapshot) -> Void] = [:]
    private var nextObserverToken: Int = 0
    private var closedFlag: Bool = false

    var dispatchedEvents: [DesktopNavEvent] {
        lock.lock()
        defer { lock.unlock() }
        return _dispatchedEvents
    }

    init(initialState: DesktopNavState = DesktopNavState(
        activeStack: [.home],
        modals: []
    )) {
        self.state = initialState
    }

    func initialState() -> DesktopNavState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    func dispatch(event: DesktopNavEvent) throws -> DispatchOutcome {
        lock.lock()
        _dispatchedEvents.append(event)
        let revisionBefore = revision
        switch event {
        case .pop, .back:
            if !state.modals.isEmpty {
                let lastIndex = state.modals.count - 1
                if state.modals[lastIndex].stack.count > 1 {
                    state.modals[lastIndex].stack.removeLast()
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
            lock.unlock()
            throw DesktopNavFailure.rejected
        }

        var snapshotToNotify: DesktopNavSnapshot?
        var observersToNotify: [@Sendable (DesktopNavSnapshot) -> Void] = []
        if revision != revisionBefore {
            snapshotToNotify = DesktopNavSnapshot(
                revision: revision,
                state: state,
                closed: closedFlag
            )
            observersToNotify = Array(observers.values)
        }
        lock.unlock()

        if let snapshotToNotify {
            for observer in observersToNotify {
                observer(snapshotToNotify)
            }
        }
        return .success
    }

    func snapshot() -> DesktopNavSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return DesktopNavSnapshot(
            revision: revision,
            state: state,
            closed: closedFlag
        )
    }

    func addSnapshotObserver(_ onSnapshot: @escaping @Sendable (Snapshot) -> Void) -> ObserverToken {
        lock.lock()
        defer { lock.unlock() }
        let token = nextObserverToken
        nextObserverToken += 1
        observers[token] = onSnapshot
        return token
    }

    func removeSnapshotObserver(_ token: ObserverToken) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return observers.removeValue(forKey: token) != nil
    }

    func close() -> [CancelEffect] {
        lock.lock()
        defer { lock.unlock() }
        closedFlag = true
        observers.removeAll()
        return []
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
            binding: binding
        )
        return (binding, store)
    }

    private func makeAdapter(
        store: ClientCoreStore<DesktopMockBinding>
    ) -> ClientCoreNavigationAdapter<DesktopMockBinding, DesktopNavState> {
        ClientCoreNavigationAdapter(
            store: store,
            navigation: { $0 },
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
        let (binding, store) = makeStore()
        let adapter = makeAdapter(store: store)
        let navigation = makeNavigation(store: store, adapter: adapter)
        try navigation.openDeepLink(URL(string: "aid://settings")!)
        XCTAssertTrue(binding.dispatchedEvents.contains(.openDeepLink("aid://settings")))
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
