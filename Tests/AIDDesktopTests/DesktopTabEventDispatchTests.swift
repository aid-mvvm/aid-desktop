// Covers event dispatch from workspace actions: select, create, next,
// previous, and one-based positional selection with range checking.

import XCTest
import AIDDesktop

final class DesktopTabEventDispatchTests: XCTestCase {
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

    func testSelectingTabEmitsSelectEvent() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertTrue(workspace.selectTab(makeID("doc-1")))
        XCTAssertEqual(recorder.events, [.select(makeID("doc-1"))])
    }

    func testCreatingNewTabEmitsCreateEventWhenAllowed() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem], allowsNewTab: true, recorder: recorder)

        XCTAssertTrue(workspace.createNewTab())
        XCTAssertEqual(recorder.events, [.createNewTab])
    }

    func testCreatingNewTabEmitsNothingWhenNotAllowed() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem], allowsNewTab: false, recorder: recorder)

        XCTAssertFalse(workspace.createNewTab())
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testNextTabEmitsSelectNextEvent() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertTrue(workspace.selectNextTab())
        XCTAssertEqual(recorder.events, [.selectNext])
    }

    func testPreviousTabEmitsSelectPreviousEvent() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertTrue(workspace.selectPreviousTab())
        XCTAssertEqual(recorder.events, [.selectPrevious])
    }

    func testNextAndPreviousEmitNothingWhenThereAreNoTabs() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [], recorder: recorder)

        XCTAssertFalse(workspace.selectNextTab())
        XCTAssertFalse(workspace.selectPreviousTab())
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testPositionalSelectionEmitsOneBasedPositionInRange() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertTrue(workspace.selectTab(atPosition: 1))
        XCTAssertTrue(workspace.selectTab(atPosition: 2))
        XCTAssertEqual(recorder.events, [.selectPosition(1), .selectPosition(2)])
    }

    func testPositionalSelectionEmitsNothingOutOfRange() {
        let recorder = EventRecorder()
        let workspace = makeWorkspace(tabs: [homeItem, documentItem], recorder: recorder)

        XCTAssertFalse(workspace.selectTab(atPosition: 0))
        XCTAssertFalse(workspace.selectTab(atPosition: 3))
        XCTAssertFalse(workspace.selectTab(atPosition: -1))
        XCTAssertTrue(recorder.events.isEmpty)
    }
}
