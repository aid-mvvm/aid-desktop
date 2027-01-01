 // Covers the Command-W close shortcut: document tabs close via the
// workspace, while the pinned home tab, no tabs, or no tab strip fall back to closing the window.

import XCTest
import AIDDesktop

@MainActor
final class DesktopTabCloseShortcutTests: XCTestCase {
    private final class Recorder {
        var events: [DesktopTabWorkspaceEvent] = []
        var fallbackCallCount = 0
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
        recorder: Recorder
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

    private func makeHandler(workspace: DesktopTabWorkspace?, recorder: Recorder) -> DesktopTabCloseShortcutHandler {
        DesktopTabCloseShortcutHandler(
            workspace: workspace,
            fallback: { recorder.fallbackCallCount += 1 }
        )
    }

    private var homeItem: DesktopTabItem {
        DesktopTabItem(identifier: makeID("home"), title: "Home", isPinnedHome: true)
    }

    private var documentItem: DesktopTabItem {
        DesktopTabItem(identifier: makeID("doc-1"), title: "Document 1")
    }

    func testActiveDocumentTabEmitsOnlyCloseEventAndDoesNotCallFallback() {
        let recorder = Recorder()
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("doc-1"),
            recorder: recorder
        )
        let handler = makeHandler(workspace: workspace, recorder: recorder)

        handler.handle()

        XCTAssertEqual(recorder.events, [.close(makeID("doc-1"))])
        XCTAssertEqual(recorder.fallbackCallCount, 0)
    }

    func testActivePinnedHomeTabWithDocumentTabsOpenCallsFallbackOnceAndEmitsNoCloseEvent() {
        let recorder = Recorder()
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("home"),
            recorder: recorder
        )
        let handler = makeHandler(workspace: workspace, recorder: recorder)

        handler.handle()

        XCTAssertTrue(recorder.events.isEmpty)
        XCTAssertEqual(recorder.fallbackCallCount, 1)
    }

    func testOnlyPinnedHomeTabCallsFallbackOnceAndEmitsNoCloseEvent() {
        let recorder = Recorder()
        let workspace = makeWorkspace(
            tabs: [homeItem],
            activeTabID: makeID("home"),
            recorder: recorder
        )
        let handler = makeHandler(workspace: workspace, recorder: recorder)

        handler.handle()

        XCTAssertTrue(recorder.events.isEmpty)
        XCTAssertEqual(recorder.fallbackCallCount, 1)
    }

    func testEmptyTabListCallsFallbackOnceAndEmitsNoCloseEvent() {
        let recorder = Recorder()
        let workspace = makeWorkspace(tabs: [], activeTabID: nil, recorder: recorder)
        let handler = makeHandler(workspace: workspace, recorder: recorder)

        handler.handle()

        XCTAssertTrue(recorder.events.isEmpty)
        XCTAssertEqual(recorder.fallbackCallCount, 1)
    }

    func testNilWorkspaceCallsFallbackOnceAndEmitsNoCloseEvent() {
        let recorder = Recorder()
        let handler = makeHandler(workspace: nil, recorder: recorder)

        handler.handle()

        XCTAssertTrue(recorder.events.isEmpty)
        XCTAssertEqual(recorder.fallbackCallCount, 1)
    }

    func testSwitchingSnapshotBetweenDocumentTabAndHomeTabChangesHandlerAction() {
        let recorder = Recorder()
        let workspace = makeWorkspace(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("doc-1"),
            recorder: recorder
        )
        let handler = makeHandler(workspace: workspace, recorder: recorder)

        handler.handle()
        XCTAssertEqual(recorder.events, [.close(makeID("doc-1"))])
        XCTAssertEqual(recorder.fallbackCallCount, 0)

        workspace.update(snapshot: DesktopTabWorkspaceSnapshot(
            tabs: [homeItem, documentItem],
            activeTabID: makeID("home"),
            allowsNewTab: true
        ))

        handler.handle()
        XCTAssertEqual(recorder.events, [.close(makeID("doc-1"))])
        XCTAssertEqual(recorder.fallbackCallCount, 1)
    }
}
