// Covers rendering inputs derived from snapshots: tab order, the pinned
// home tab, titles, the active item, new-tab allowance, and snapshot replacement.

import XCTest
import AIDDesktop

final class DesktopTabSnapshotTests: XCTestCase {
    private func makeID(_ rawValue: String) -> DesktopTabID {
        guard let id = DesktopTabID(rawValue: rawValue) else {
            XCTFail("Expected a valid tab identifier for \(rawValue)")
            return DesktopTabID(rawValue: "fallback")!
        }
        return id
    }

    private func makeWorkspace(
        tabs: [DesktopTabItem],
        activeTabID: DesktopTabID?,
        allowsNewTab: Bool
    ) -> DesktopTabWorkspace {
        DesktopTabWorkspace(
            snapshot: DesktopTabWorkspaceSnapshot(
                tabs: tabs,
                activeTabID: activeTabID,
                allowsNewTab: allowsNewTab
            ),
            eventHandler: { _ in }
        )
    }

    private var homeItem: DesktopTabItem {
        DesktopTabItem(identifier: makeID("home"), title: "Home", isPinnedHome: true)
    }

    private var documentItem: DesktopTabItem {
        DesktopTabItem(identifier: makeID("doc-1"), title: "Document 1")
    }

    func testOrderedTabIdentifiersFollowSnapshotOrder() {
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("home"),
            allowsNewTab: true
        )

        XCTAssertEqual(workspace.orderedTabIDs, [makeID("home"), makeID("doc-1")])
        XCTAssertEqual(workspace.tabIDs, [makeID("home"), makeID("doc-1")])
        XCTAssertEqual(workspace.orderedIdentifiers, [makeID("home"), makeID("doc-1")])
    }

    func testPinnedHomeTabIsReportedAsPinned() {
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("home"),
            allowsNewTab: true
        )

        XCTAssertTrue(workspace.snapshot.tabs[0].isPinnedHome)
        XCTAssertTrue(workspace.snapshot.tabs[0].isHome)
        XCTAssertTrue(workspace.snapshot.tabs[0].isPinned)
        XCTAssertFalse(workspace.snapshot.tabs[1].isPinnedHome)
        XCTAssertFalse(workspace.snapshot.tabs[1].isHome)
    }

    func testTitlesComeFromSnapshot() {
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("home"),
            allowsNewTab: true
        )

        XCTAssertEqual(workspace.snapshot.tabs.map(\.title), ["Home", "Document 1"])
    }

    func testActiveItemMatchesActiveTabID() {
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("doc-1"),
            allowsNewTab: true
        )

        XCTAssertEqual(workspace.activeItem, documentItem)
        XCTAssertEqual(workspace.activeTab, documentItem)
    }

    func testActiveItemIsNilWhenNoActiveTabID() {
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: nil,
            allowsNewTab: true
        )

        XCTAssertNil(workspace.activeItem)
        XCTAssertNil(workspace.activeTab)
    }

    func testAllowsNewTabReflectsSnapshot() {
        let allowed = makeWorkspace(
            tabs: [homeItem],
            activeTabID: makeID("home"),
            allowsNewTab: true
        )
        let disallowed = makeWorkspace(
            tabs: [homeItem],
            activeTabID: makeID("home"),
            allowsNewTab: false
        )

        XCTAssertTrue(allowed.snapshot.allowsNewTab)
        XCTAssertTrue(allowed.snapshot.canCreateNewTab)
        XCTAssertFalse(disallowed.snapshot.allowsNewTab)
        XCTAssertFalse(disallowed.snapshot.canCreateNewTab)
    }

    func testReplacingSnapshotChangesWhatWorkspaceReports() {
        let workspace = makeWorkspace(
            tabs: [homeItem],
            activeTabID: makeID("home"),
            allowsNewTab: true
        )

        workspace.update(snapshot: DesktopTabWorkspaceSnapshot(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("doc-1"),
            allowsNewTab: false
        ))

        XCTAssertEqual(workspace.orderedTabIDs, [makeID("home"), makeID("doc-1")])
        XCTAssertEqual(workspace.activeItem, documentItem)
        XCTAssertFalse(workspace.snapshot.allowsNewTab)
    }

    func testSetSnapshotReplacesSnapshot() {
        let workspace = makeWorkspace(
            tabs: [homeItem],
            activeTabID: makeID("home"),
            allowsNewTab: true
        )

        workspace.setSnapshot(DesktopTabWorkspaceSnapshot(
            tabs: [documentItem],
            activeTabID: makeID("doc-1"),
            allowsNewTab: true
        ))

        XCTAssertEqual(workspace.orderedTabIDs, [makeID("doc-1")])
        XCTAssertEqual(workspace.activeItem, documentItem)
    }

    func testWorkspaceDoesNotInventTabsForEmptySnapshot() {
        let workspace = DesktopTabWorkspace(eventHandler: { _ in })

        XCTAssertTrue(workspace.snapshot.tabs.isEmpty)
        XCTAssertTrue(workspace.orderedTabIDs.isEmpty)
        XCTAssertNil(workspace.snapshot.activeTabID)
        XCTAssertNil(workspace.activeItem)
    }
}
