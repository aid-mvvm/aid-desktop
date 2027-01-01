import XCTest
import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers
import AIDDesktop
import AIDIOS
import SampleClientCoreBindings
import DesktopItemsSampleApp

@MainActor
final class DesktopItemsSampleFlowTests: XCTestCase {
    private func makeController(mode: SampleTransportMode) throws -> DesktopItemsSampleController {
        try DesktopItemsSampleController(mode: mode)
    }

    func testMainFlowLoadSelectDetailAndNavigateBack() throws {
        let controller = try makeController(mode: .success)

        try controller.loadList(executeEffects: false)
        guard case .loading = controller.store.state.list else {
            XCTFail("Expected list to be loading")
            return
        }

        try controller.loadList()
        guard case .loaded(let items) = controller.store.state.list else {
            XCTFail("Expected list to be loaded")
            return
        }
        XCTAssertEqual(items.count, 3)
        XCTAssertNil(controller.activeDetailItemId)

        // Opening an item opens a document tab for that item and makes it active.
        try controller.openItem("item-1")
        XCTAssertEqual(controller.activeDetailItemId, "item-1")
        guard case .loaded(let item) = controller.store.state.detail else {
            XCTFail("Expected detail to be loaded")
            return
        }
        XCTAssertEqual(item.id, "item-1")
        XCTAssertTrue(controller.tabs.snapshot.tabs.contains { $0.identifier.rawValue == "item:item-1" })
        XCTAssertEqual(controller.tabs.snapshot.activeTabID?.rawValue, "item:item-1")

        // Back on a detail tab root fails with CannotPopRoot and does not
        // return to the list; the detail tab stays active.
        XCTAssertThrowsError(try controller.navigation.performBack()) { error in
            let description = String(describing: error)
            XCTAssertTrue(
                description.contains("CannotPopRoot") || description.contains("cannotPopRoot"),
                "Expected CannotPopRoot, got \(description)"
            )
        }
        XCTAssertEqual(controller.activeDetailItemId, "item-1")
        XCTAssertEqual(controller.tabs.snapshot.activeTabID?.rawValue, "item:item-1")

        // Returning to the list is done by selecting the pinned home tab.
        controller.selectHomeTab()
        XCTAssertNil(controller.activeDetailItemId)
        XCTAssertEqual(controller.tabs.snapshot.activeTabID?.rawValue, "home")
        XCTAssertFalse(controller.navigation.canGoBack)
    }

    func testEmptyStateFlow() throws {
        let controller = try makeController(mode: .empty)

        try controller.loadList()

        guard case .empty = controller.store.state.list else {
            XCTFail("Expected list to be empty")
            return
        }
    }

    func testErrorStateFlowForListAndDetail() throws {
        let controller = try makeController(mode: .error)

        try controller.loadList()
        guard case .error(let message) = controller.store.state.list else {
            XCTFail("Expected list to be in error state")
            return
        }
        XCTAssertFalse(message.isEmpty)

        controller.mode = .success
        try controller.loadList()
        guard case .loaded = controller.store.state.list else {
            XCTFail("Expected list to be loaded")
            return
        }

        controller.mode = .error
        try controller.openItem("item-1")
        guard case .error(let failedId, let detailMessage) = controller.store.state.detail else {
            XCTFail("Expected detail to be in error state")
            return
        }
        XCTAssertEqual(failedId, "item-1")
        XCTAssertFalse(detailMessage.isEmpty)

        controller.mode = .success
        try controller.retryDetail("item-1")
        guard case .loaded(let item) = controller.store.state.detail else {
            XCTFail("Expected detail to be loaded")
            return
        }
        XCTAssertEqual(item.id, "item-1")
    }

    func testDeepLinkOpensDetailScreen() throws {
        let controller = try makeController(mode: .success)

        try controller.loadList()
        try controller.openDeepLink(URL(string: "aid://items/detail?id=item-2")!)

        XCTAssertEqual(controller.activeDetailItemId, "item-2")
        guard case .loaded(let item) = controller.store.state.detail else {
            XCTFail("Expected detail to be loaded")
            return
        }
        XCTAssertEqual(item.id, "item-2")
        XCTAssertFalse(controller.navigation.canGoBack)
        XCTAssertTrue(controller.tabs.snapshot.tabs.contains { $0.identifier.rawValue == "item:item-2" })
        XCTAssertEqual(controller.tabs.snapshot.activeTabID?.rawValue, "item:item-2")

        // A second deep link to the same item focuses the existing tab
        // instead of opening a duplicate.
        let tabCountBefore = controller.tabs.snapshot.tabs.count
        try controller.openDeepLink(URL(string: "aid://items/detail?id=item-2")!)
        XCTAssertEqual(controller.tabs.snapshot.tabs.count, tabCountBefore)
        XCTAssertEqual(controller.activeDetailItemId, "item-2")
        XCTAssertEqual(controller.tabs.snapshot.activeTabID?.rawValue, "item:item-2")
    }

    func testCloseCancelsInFlightEffects() throws {
        let controller = try makeController(mode: .success)

        try controller.loadList(executeEffects: false)
        let cancelledEffects = controller.close()

        XCTAssertFalse(cancelledEffects.isEmpty)
    }

    func testRenderLightAndDarkScreenshots() throws {
        let listController = try makeController(mode: .success)
        try listController.loadList()

        let detailController = try makeController(mode: .success)
        try detailController.loadList()
        try detailController.openDeepLink(URL(string: "aid://items/detail?id=item-2")!)

        // The detail screenshot is rendered with a document tab open, so
        // the tab strip (home plus the item tab) is present in the view.
        XCTAssertGreaterThan(detailController.tabs.snapshot.tabs.count, 1)
        XCTAssertEqual(detailController.tabs.snapshot.activeTabID?.rawValue, "item:item-2")
        XCTAssertEqual(detailController.activeDetailItemId, "item-2")

        let cases: [(controller: DesktopItemsSampleController, colorScheme: ColorScheme, filename: String)] = [
            (listController, .light, "desktop-items-list-light.png"),
            (listController, .dark, "desktop-items-list-dark.png"),
            (detailController, .light, "desktop-items-detail-light.png"),
            (detailController, .dark, "desktop-items-detail-dark.png"),
        ]

        for testCase in cases {
            guard let image = renderScreenshot(controller: testCase.controller, colorScheme: testCase.colorScheme) else {
                XCTFail("Expected a rendered CGImage for \(testCase.filename)")
                continue
            }
            XCTAssertGreaterThan(image.width, 0, "Expected positive width for \(testCase.filename)")
            XCTAssertGreaterThan(image.height, 0, "Expected positive height for \(testCase.filename)")
            writePNG(image, filename: testCase.filename)
        }
    }

    private func renderScreenshot(controller: DesktopItemsSampleController, colorScheme: ColorScheme) -> CGImage? {
        var renderedImage: CGImage?
        let appearanceName: NSAppearance.Name = colorScheme == .dark ? .darkAqua : .aqua
        NSAppearance(named: appearanceName)?.performAsCurrentDrawingAppearance {
            let renderer = ImageRenderer(
                content: DesktopItemsScreenshotView(controller: controller, colorScheme: colorScheme)
            )
            renderer.proposedSize = .init(width: 1024, height: 680)
            renderer.scale = 2.0
            renderedImage = renderer.cgImage
        }
        return renderedImage
    }

    private func writePNG(_ image: CGImage, filename: String) {
        guard let directory = ProcessInfo.processInfo.environment["AID_SCREENSHOT_DIR"], !directory.isEmpty else {
            return
        }
        let url = URL(fileURLWithPath: directory).appendingPathComponent(filename)
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return
        }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
}
