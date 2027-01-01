// Covers reorder and close behavior: document tabs can be closed and
// reordered, the pinned home tab cannot, and reorder destinations are
// clamped so the pinned home tab stays first.

import XCTest
import AIDDesktop

final class DesktopTabReorderCloseTests: XCTestCase {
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
        recorder: EventRecorder
    ) -> DesktopTabWorkspace {
        DesktopTabWorkspace(
            snapshot: DesktopTabWorkspaceSnapshot(
                tabs: tabs,
                activeTabID: tabs.first?.identifier,
                allowsNewTab: true
            ),
            eventHandler: { recorder.events.append($0) }
        )
    }

    private var homeItem: DesktopTabItem {
        DesktopTabItem(identifier: makeID("home"), title: "Home", isPinnedHome: true)
    }

    private var firstDocument: DesktopTabItem {
        DesktopTabItem(identifier: makeID("doc-1"), title: "Document 1")
    }

    private var secondDocument: DesktopTabItem {
        DesktopTabItem(identifier: makeID("doc-2"), title: "Document 2")
    }

    func testClosingDocumentTabEmitsCloseEvent() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument], recorder: recorder)

        XCTAssertTrue(workspace.closeTab(makeID("doc-1")))
        XCTAssertEqual(recorder.events, [.close(makeID("doc-1"))])
    }

    func testClosingPinnedHomeTabEmitsNothing() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument], recorder: recorder)

        XCTAssertFalse(workspace.closeTab(makeID("home")))
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testClosingUnknownTabEmitsNothing() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument], recorder: recorder)

        XCTAssertFalse(workspace.closeTab(makeID("unknown")))
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testReorderingPinnedHomeTabEmitsNothing() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument, secondDocument], recorder: recorder)

        XCTAssertFalse(workspace.reorderTab(makeID("home"), toIndex: 2))
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testReorderingDocumentTabEmitsRequestedIndex() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument, secondDocument], recorder: recorder)

        XCTAssertTrue(workspace.reorderTab(makeID("doc-1"), toIndex: 2))
        XCTAssertEqual(recorder.events, [.reorder(makeID("doc-1"), toIndex: 2)])
    }

    func testReorderingDocumentTabClampsBelowPinnedHomeTab() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument, secondDocument], recorder: recorder)

        XCTAssertTrue(workspace.reorderTab(makeID("doc-1"), toIndex: 0))
        XCTAssertEqual(recorder.events, [.reorder(makeID("doc-1"), toIndex: 1)])
    }

    func testReorderingDocumentTabClampsBeyondLastIndex() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument, secondDocument], recorder: recorder)

        XCTAssertTrue(workspace.reorderTab(makeID("doc-1"), toIndex: 99))
        XCTAssertEqual(recorder.events, [.reorder(makeID("doc-1"), toIndex: 2)])
    }

    func testReorderingUnknownTabEmitsNothing() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, firstDocument], recorder: recorder)

        XCTAssertFalse(workspace.reorderTab(makeID("unknown"), toIndex: 1))
        XCTAssertTrue(recorder.events.isEmpty)
    }
}
