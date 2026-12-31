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

        try controller.openItem("item-1")
        XCTAssertEqual(controller.activeDetailItemId, "item-1")
        guard case .loaded(let item) = controller.store.state.detail else {
            XCTFail("Expected detail to be loaded")
            return
        }
        XCTAssertEqual(item.id, "item-1")
        XCTAssertTrue(controller.navigation.canGoBack)

        controller.goBack()
        XCTAssertNil(controller.activeDetailItemId)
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
        XCTAssertTrue(controller.navigation.canGoBack)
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
