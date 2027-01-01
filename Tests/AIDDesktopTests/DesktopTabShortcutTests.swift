// Covers keyboard shortcut intents routed through the workspace shortcut
// handler, including disallowed new tabs and closing the pinned home tab.

import XCTest
import AIDDesktop

final class DesktopTabShortcutTests: XCTestCase {
    private final class EventRecorder {
        var events: [DesktopTabWorkspaceEvent] = []
    }

    private func makeID(_ rawValue: String) -> DesktopTabID {
        guard let id = DesktopTabID(rawValue: rawValue) else {
            XCTFail("Expected a valid tab identifier for \(rawValue)")
            return DesktopTabID(rawValue: "fallback")!
        }
        return id
    }

    private func makeWorkspace(
        tabs: [DesktopTabItem],
        activeTabID: DesktopTabID? = nil,
        allowsNewTab: Bool = true,
        recorder: EventRecorder
    ) -> DesktopTabWorkspace {
        DesktopTabWorkspace(
            snapshot: DesktopTabWorkspaceSnapshot(
                tabs: tabs,
                activeTabID: activeTabID,
                allowsNewTab: allowsNewTab
            ),
            eventHandler: { recorder.events.append($0) }
        )
    }

    private var homeItem: DesktopTabItem {
        DesktopTabItem(identifier: makeID("home"), title: "Home", isPinnedHome: true)
    }

    private var documentItem: DesktopTabItem {
        DesktopTabItem(identifier: makeID("doc-1"), title: "Document 1")
    }

    func testNewTabShortcutEmitsCreateEvent() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem], recorder: recorder)

        XCTAssertTrue(workspace.handleKeyboardShortcut(.newTab))
        XCTAssertEqual(recorder.events, [.createNewTab])
    }

    func testNewTabShortcutEmitsNothingWhenNewTabsNotAllowed() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem], allowsNewTab: false, recorder: recorder)

        XCTAssertFalse(workspace.handleKeyboardShortcut(.newTab))
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testCloseActiveTabShortcutEmitsCloseForDocumentTab() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("doc-1"),
            recorder: recorder
        )

        XCTAssertTrue(workspace.handleKeyboardShortcut(.closeActiveTab))
        XCTAssertEqual(recorder.events, [.close(makeID("doc-1"))])
    }

    func testCloseActiveTabShortcutEmitsNothingForPinnedHomeTab() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("home"),
            recorder: recorder
        )

        XCTAssertFalse(workspace.handleKeyboardShortcut(.closeActiveTab))
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testNextTabShortcutEmitsSelectNextEvent() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertTrue(workspace.handleKeyboardShortcut(.nextTab))
        XCTAssertEqual(recorder.events, [.selectNext])
    }

    func testPreviousTabShortcutEmitsSelectPreviousEvent() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertTrue(workspace.handleKeyboardShortcut(.previousTab))
        XCTAssertEqual(recorder.events, [.selectPrevious])
    }

    func testPositionShortcutsOneThroughNineEmitOneBasedPositions() {
        let tabs = (1...9).map { index in
            DesktopTabItem(identifier: makeID("doc-\(index)"), title: "Document \(index)")
        }
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: tabs, recorder: recorder)

        for position in 1...9 {
            XCTAssertTrue(
                workspace.handleKeyboardShortcut(.selectPosition(position)),
                "Expected position \(position) to be accepted"
            )
        }
        XCTAssertEqual(recorder.events, (1...9).map { .selectPosition($0) })
    }

    func testPositionShortcutOutOfRangeEmitsNothing() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertFalse(workspace.handleKeyboardShortcut(.selectPosition(0)))
        XCTAssertFalse(workspace.handleKeyboardShortcut(.selectPosition(3)))
        XCTAssertTrue(recorder.events.isEmpty)
    }
}
