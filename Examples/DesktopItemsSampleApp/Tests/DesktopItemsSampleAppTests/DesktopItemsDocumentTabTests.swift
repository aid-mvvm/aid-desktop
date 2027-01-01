// Document tabs: opening an item creates (or focuses) a tab for that item
// alongside the pinned home tab. Strip events, workspace operations, and
// keyboard shortcuts act on those tabs, Command-W closes only a document
// tab, and back at a detail root fails instead of returning home.
import XCTest
import AIDDesktop
import AIDIOS
import SampleClientCoreBindings
import DesktopItemsSampleApp

@MainActor
final class DesktopItemsDocumentTabTests: XCTestCase {
    private func makeController() throws -> DesktopItemsSampleController {
        try DesktopItemsSampleController(mode: .success)
    }

    private func tabIDs(_ controller: DesktopItemsSampleController) -> [String] {
        controller.tabs.snapshot.tabs.map(\.identifier.rawValue)
    }

    private func activeTabID(_ controller: DesktopItemsSampleController) -> String? {
        controller.tabs.snapshot.activeTabID?.rawValue
    }

    private func applyStripEvent(
        _ stripEvent: DesktopTabWorkspaceEvent,
        to controller: DesktopItemsSampleController,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let event = DesktopItemsTabMapping.event(for: stripEvent, in: controller.store.state.tabs) else {
            XCTFail("Expected a mapped event for \(stripEvent)", file: file, line: line)
            return
        }
        _ = try? controller.store.dispatch(event)
        controller.refreshTabSnapshot()
    }

    func testInitialSnapshotMapsPinnedHomeTab() throws {
        let controller = try makeController()

        XCTAssertEqual(tabIDs(controller), ["home"])
        XCTAssertEqual(activeTabID(controller), "home")
        XCTAssertTrue(controller.tabs.snapshot.tabs.first?.isPinnedHome == true)
        XCTAssertFalse(controller.tabs.snapshot.allowsNewTab)
    }

    func testOpeningItemMapsDocumentTabAndMakesItActive() throws {
        let controller = try makeController()
        try controller.loadList()

        try controller.openItem("item-1")

        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1"])
        XCTAssertEqual(activeTabID(controller), "item:item-1")
        XCTAssertEqual(controller.activeDetailItemId, "item-1")
        XCTAssertFalse(controller.tabs.snapshot.tabs.last?.isPinnedHome ?? true)
    }

    func testOpeningSameItemAgainFocusesExistingTab() throws {
        let controller = try makeController()
        try controller.loadList()

        try controller.openItem("item-1")
        try controller.openItem("item-2")
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1", "item:item-2"])

        try controller.openItem("item-1")

        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1", "item:item-2"])
        XCTAssertEqual(activeTabID(controller), "item:item-1")
        XCTAssertEqual(controller.activeDetailItemId, "item-1")
    }

    func testMappingStripSelectEventSelectsTab() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")
        controller.selectHomeTab()
        XCTAssertEqual(activeTabID(controller), "home")

        applyStripEvent(.select(DesktopTabID("item:item-1")!), to: controller)

        XCTAssertEqual(activeTabID(controller), "item:item-1")
        XCTAssertEqual(controller.activeDetailItemId, "item-1")
    }

    func testMappingStripCloseEventClosesTab() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")

        applyStripEvent(.close(DesktopTabID("item:item-1")!), to: controller)

        XCTAssertEqual(tabIDs(controller), ["home", "item:item-2"])
    }

    func testMappingStripReorderEventReordersTabs() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")

        applyStripEvent(.reorder(DesktopTabID("item:item-2")!, toIndex: 1), to: controller)

        XCTAssertEqual(tabIDs(controller), ["home", "item:item-2", "item:item-1"])
    }

    func testMappingStripNextAndPreviousEventsMoveSelection() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")
        controller.selectHomeTab()

        applyStripEvent(.selectNext, to: controller)
        XCTAssertEqual(activeTabID(controller), "item:item-1")

        applyStripEvent(.selectNext, to: controller)
        XCTAssertEqual(activeTabID(controller), "item:item-2")

        applyStripEvent(.selectPrevious, to: controller)
        XCTAssertEqual(activeTabID(controller), "item:item-1")
    }

    func testReorderingAndClosingTabsThroughDesktopWorkspace() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")

        XCTAssertTrue(controller.tabs.reorderTab(DesktopTabID("item:item-2")!, toIndex: 1))
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-2", "item:item-1"])

        XCTAssertTrue(controller.tabs.closeTab(DesktopTabID("item:item-2")!))
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1"])

        // The pinned home tab cannot be closed or reordered.
        XCTAssertFalse(controller.tabs.closeTab(DesktopTabID("home")!))
        XCTAssertFalse(controller.tabs.reorderTab(DesktopTabID("home")!, toIndex: 1))
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1"])
    }

    func testDeepLinkFocusesExistingItemTabOrOpensNewOne() throws {
        let controller = try makeController()
        try controller.loadList()

        try controller.openDeepLink(URL(string: "aid://items/detail?id=item-2")!)
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-2"])
        XCTAssertEqual(activeTabID(controller), "item:item-2")

        try controller.openItem("item-1")
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-2", "item:item-1"])

        try controller.openDeepLink(URL(string: "aid://items/detail?id=item-2")!)
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-2", "item:item-1"])
        XCTAssertEqual(activeTabID(controller), "item:item-2")
        XCTAssertEqual(controller.activeDetailItemId, "item-2")
    }

    func testKeyboardShortcutNextPreviousAndSelectPosition() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")
        controller.selectHomeTab()

        XCTAssertTrue(controller.tabs.handleKeyboardShortcut(.nextTab))
        XCTAssertEqual(activeTabID(controller), "item:item-1")

        XCTAssertTrue(controller.tabs.handleKeyboardShortcut(.nextTab))
        XCTAssertEqual(activeTabID(controller), "item:item-2")

        XCTAssertTrue(controller.tabs.handleKeyboardShortcut(.previousTab))
        XCTAssertEqual(activeTabID(controller), "item:item-1")

        XCTAssertTrue(controller.tabs.handleKeyboardShortcut(.selectPosition(1)))
        XCTAssertEqual(activeTabID(controller), "home")

        XCTAssertTrue(controller.tabs.handleKeyboardShortcut(.selectPosition(3)))
        XCTAssertEqual(activeTabID(controller), "item:item-2")
    }

    func testKeyboardShortcutCloseActiveDocumentTab() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")

        XCTAssertTrue(controller.tabs.handleKeyboardShortcut(.closeActiveTab))

        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1"])
    }

    func testCommandWClosesActiveDocumentTab() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        try controller.openItem("item-2")

        var fallbackCalled = false
        let handler = DesktopTabCloseShortcutHandler(
            workspace: controller.tabs,
            fallback: { fallbackCalled = true }
        )
        XCTAssertTrue(handler.closesDocumentTab)

        handler.handle()

        XCTAssertFalse(fallbackCalled)
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1"])
    }

    func testCommandWOnPinnedHomeTabFallsBackAndDoesNotCloseHome() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")
        controller.selectHomeTab()

        XCTAssertFalse(controller.tabs.closeActiveTab())
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1"])

        var fallbackCalled = false
        let handler = DesktopTabCloseShortcutHandler(
            workspace: controller.tabs,
            fallback: { fallbackCalled = true }
        )
        XCTAssertFalse(handler.closesDocumentTab)

        handler.handle()

        XCTAssertTrue(fallbackCalled)
        XCTAssertEqual(tabIDs(controller), ["home", "item:item-1"])
        XCTAssertEqual(activeTabID(controller), "home")
    }

    func testBackOnDetailRootFailsAndSelectHomeTabReturnsHome() throws {
        let controller = try makeController()
        try controller.loadList()
        try controller.openItem("item-1")

        XCTAssertThrowsError(try controller.navigation.performBack()) { error in
            let description = String(describing: error)
            XCTAssertTrue(
                description.contains("CannotPopRoot") || description.contains("cannotPopRoot"),
                "Expected CannotPopRoot, got \(description)"
            )
        }
        XCTAssertEqual(controller.activeDetailItemId, "item-1")
        XCTAssertEqual(activeTabID(controller), "item:item-1")

        controller.selectHomeTab()

        XCTAssertNil(controller.activeDetailItemId)
        XCTAssertEqual(activeTabID(controller), "home")
    }
}
