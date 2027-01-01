import Combine
import Foundation

public struct DesktopTabID: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init?(_ rawValue: String) {
        guard !rawValue.isEmpty else { return nil }
        self.rawValue = rawValue
    }

    public init?(rawValue: String) {
        guard !rawValue.isEmpty else { return nil }
        self.rawValue = rawValue
    }

    public var value: String { rawValue }
    public var description: String { rawValue }
}

public struct DesktopTabItem: Hashable, Sendable, Identifiable {
    public let identifier: DesktopTabID
    public let title: String
    public let isPinnedHome: Bool

    public init(identifier: DesktopTabID, title: String, isPinnedHome: Bool = false) {
        self.identifier = identifier
        self.title = title
        self.isPinnedHome = isPinnedHome
    }

    public init(id: DesktopTabID, title: String, isPinnedHome: Bool = false) {
        self.init(identifier: id, title: title, isPinnedHome: isPinnedHome)
    }

    public var id: DesktopTabID { identifier }
    public var isHome: Bool { isPinnedHome }
    public var isPinned: Bool { isPinnedHome }
}

public struct DesktopTabWorkspaceSnapshot: Hashable, Sendable {
    public let tabs: [DesktopTabItem]
    public let activeTabID: DesktopTabID?
    public let allowsNewTab: Bool

    public init(tabs: [DesktopTabItem], activeTabID: DesktopTabID?, allowsNewTab: Bool) {
        self.tabs = tabs
        self.activeTabID = activeTabID
        self.allowsNewTab = allowsNewTab
    }

    public init(tabs: [DesktopTabItem], activeTabIdentifier: DesktopTabID?, allowsNewTab: Bool) {
        self.init(tabs: tabs, activeTabID: activeTabIdentifier, allowsNewTab: allowsNewTab)
    }

    public init(tabs: [DesktopTabItem], activeTabID: DesktopTabID?, canCreateNewTab: Bool) {
        self.init(tabs: tabs, activeTabID: activeTabID, allowsNewTab: canCreateNewTab)
    }

    public var activeTabIdentifier: DesktopTabID? { activeTabID }
    public var canCreateNewTab: Bool { allowsNewTab }
    public var allowsCreatingNewTab: Bool { allowsNewTab }
}

public enum DesktopTabWorkspaceEvent: Hashable, Sendable {
    case createNewTab
    case select(DesktopTabID)
    case close(DesktopTabID)
    case reorder(DesktopTabID, toIndex: Int)
    case selectNext
    case selectPrevious
    case selectPosition(Int)

    // Labeled conveniences are expressed through the cases above; these
    // helpers keep call sites readable without adding new cases.
    public static func selectTab(_ id: DesktopTabID) -> Self { .select(id) }
    public static func closeTab(_ id: DesktopTabID) -> Self { .close(id) }
    public static func reorderTab(_ id: DesktopTabID, toIndex: Int) -> Self { .reorder(id, toIndex: toIndex) }
    public static func selectTabAtPosition(_ position: Int) -> Self { .selectPosition(position) }
}

public typealias DesktopTabEvent = DesktopTabWorkspaceEvent
public typealias DesktopTabWorkspaceSnapshotAlias = DesktopTabWorkspaceSnapshot

public enum DesktopTabKeyboardShortcut: Hashable, Sendable {
    case newTab
    case closeActiveTab
    case nextTab
    case previousTab
    case selectPosition(Int)
}

public typealias DesktopTabKeyboardIntent = DesktopTabKeyboardShortcut

public final class DesktopTabWorkspace: ObservableObject, @unchecked Sendable {
    public typealias EventHandler = (DesktopTabWorkspaceEvent) -> Void

    @Published public private(set) var snapshot: DesktopTabWorkspaceSnapshot
    private let eventHandler: EventHandler

    public init(snapshot: DesktopTabWorkspaceSnapshot, eventHandler: @escaping EventHandler) {
        self.snapshot = snapshot
        self.eventHandler = eventHandler
    }

    public convenience init(snapshot: DesktopTabWorkspaceSnapshot, handler: @escaping EventHandler) {
        self.init(snapshot: snapshot, eventHandler: handler)
    }

    public convenience init(eventHandler: @escaping EventHandler) {
        self.init(snapshot: DesktopTabWorkspaceSnapshot(tabs: [], activeTabID: nil, allowsNewTab: true), eventHandler: eventHandler)
    }

    public convenience init(handler: @escaping EventHandler) {
        self.init(eventHandler: handler)
    }

    public func update(snapshot: DesktopTabWorkspaceSnapshot) {
        self.snapshot = snapshot
    }

    public func setSnapshot(_ snapshot: DesktopTabWorkspaceSnapshot) {
        update(snapshot: snapshot)
    }

    public func replaceSnapshot(with snapshot: DesktopTabWorkspaceSnapshot) {
        update(snapshot: snapshot)
    }

    public func provideSnapshot(_ snapshot: DesktopTabWorkspaceSnapshot) {
        update(snapshot: snapshot)
    }

    public var orderedTabIDs: [DesktopTabID] {
        snapshot.tabs.map(\.identifier)
    }

    public var tabIDs: [DesktopTabID] { orderedTabIDs }
    public var orderedIdentifiers: [DesktopTabID] { orderedTabIDs }

    public var activeItem: DesktopTabItem? {
        guard let activeTabID = snapshot.activeTabID else { return nil }
        return snapshot.tabs.first { $0.identifier == activeTabID }
    }

    public var activeTab: DesktopTabItem? { activeItem }

    @discardableResult
    private func emit(_ event: DesktopTabWorkspaceEvent) -> Bool {
        eventHandler(event)
        return true
    }

    @discardableResult
    public func createNewTab() -> Bool {
        guard snapshot.allowsNewTab else { return false }
        return emit(.createNewTab)
    }

    @discardableResult
    public func selectTab(_ id: DesktopTabID) -> Bool {
        emit(.select(id))
    }

    @discardableResult
    public func select(_ id: DesktopTabID) -> Bool {
        selectTab(id)
    }

    @discardableResult
    public func closeTab(_ id: DesktopTabID) -> Bool {
        guard let item = snapshot.tabs.first(where: { $0.identifier == id }) else { return false }
        guard !item.isPinnedHome else { return false }
        return emit(.close(id))
    }

    @discardableResult
    public func close(_ id: DesktopTabID) -> Bool {
        closeTab(id)
    }

    @discardableResult
    public func reorderTab(_ id: DesktopTabID, toIndex: Int) -> Bool {
        guard let item = snapshot.tabs.first(where: { $0.identifier == id }) else { return false }
        guard !item.isPinnedHome else { return false }
        guard !snapshot.tabs.isEmpty else { return false }
        let hasPinnedHome = snapshot.tabs.contains { $0.isPinnedHome }
        let lowerBound = hasPinnedHome ? 1 : 0
        let upperBound = snapshot.tabs.count - 1
        guard upperBound >= lowerBound else { return false }
        let clamped = min(max(toIndex, lowerBound), upperBound)
        return emit(.reorder(id, toIndex: clamped))
    }

    @discardableResult
    public func reorder(_ id: DesktopTabID, toIndex: Int) -> Bool {
        reorderTab(id, toIndex: toIndex)
    }

    @discardableResult
    public func moveTab(_ id: DesktopTabID, toIndex: Int) -> Bool {
        reorderTab(id, toIndex: toIndex)
    }

    @discardableResult
    public func selectNextTab() -> Bool {
        guard !snapshot.tabs.isEmpty else { return false }
        return emit(.selectNext)
    }

    @discardableResult
    public func selectNext() -> Bool {
        selectNextTab()
    }

    @discardableResult
    public func selectPreviousTab() -> Bool {
        guard !snapshot.tabs.isEmpty else { return false }
        return emit(.selectPrevious)
    }

    @discardableResult
    public func selectPrevious() -> Bool {
        selectPreviousTab()
    }

    @discardableResult
    public func selectTab(atPosition position: Int) -> Bool {
        guard position >= 1, position <= snapshot.tabs.count else { return false }
        return emit(.selectPosition(position))
    }

    @discardableResult
    public func selectPosition(_ position: Int) -> Bool {
        selectTab(atPosition: position)
    }

    @discardableResult
    public func selectTabAtPosition(_ position: Int) -> Bool {
        selectTab(atPosition: position)
    }

    @discardableResult
    public func closeActiveTab() -> Bool {
        guard let activeTabID = snapshot.activeTabID else { return false }
        return closeTab(activeTabID)
    }

    @discardableResult
    public func handleKeyboardShortcut(_ shortcut: DesktopTabKeyboardShortcut) -> Bool {
        switch shortcut {
        case .newTab:
            return createNewTab()
        case .closeActiveTab:
            return closeActiveTab()
        case .nextTab:
            return selectNextTab()
        case .previousTab:
            return selectPreviousTab()
        case .selectPosition(let position):
            return selectTab(atPosition: position)
        }
    }

    @discardableResult
    public func handleShortcut(_ shortcut: DesktopTabKeyboardShortcut) -> Bool {
        handleKeyboardShortcut(shortcut)
    }

    @discardableResult
    public func performKeyboardShortcut(_ shortcut: DesktopTabKeyboardShortcut) -> Bool {
        handleKeyboardShortcut(shortcut)
    }

    @discardableResult
    public func handle(_ shortcut: DesktopTabKeyboardShortcut) -> Bool {
        handleKeyboardShortcut(shortcut)
    }

    @discardableResult
    public func newTabShortcut() -> Bool { createNewTab() }
    @discardableResult
    public func closeActiveTabShortcut() -> Bool { closeActiveTab() }
    @discardableResult
    public func nextTabShortcut() -> Bool { selectNextTab() }
    @discardableResult
    public func previousTabShortcut() -> Bool { selectPreviousTab() }
    @discardableResult
    public func selectPositionShortcut(_ position: Int) -> Bool { selectTab(atPosition: position) }
}
