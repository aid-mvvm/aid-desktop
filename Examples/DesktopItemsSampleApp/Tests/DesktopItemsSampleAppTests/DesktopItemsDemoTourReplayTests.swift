// Covers replaying the macOS demo tour fixture through DesktopItemsSampleController.
import Foundation
import XCTest
@testable import DesktopItemsSampleApp

@MainActor
final class DesktopItemsDemoTourReplayTests: XCTestCase {
    private func fixtureURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("fixtures/demo/demo_tour.json")
    }

    private func expectedMacOSSceneIds(from data: Data) throws -> [String] {
        let object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        guard let root = object as? [String: Any], let scenes = root["scenes"] as? [[String: Any]] else {
            throw DemoTourError.invalid("Fixture missing scenes")
        }
        return scenes.compactMap { scene in
            guard let platforms = scene["platforms"] as? [String], platforms.contains("macos"),
                  let id = scene["id"] as? String else { return nil }
            return id
        }
    }

    func testReplayCompletesAllMacOSScenesAndLeavesConsistentTabSnapshot() throws {
        let data = try Data(contentsOf: fixtureURL())
        let expectedSceneIds = try expectedMacOSSceneIds(from: data)
        XCTAssertEqual(expectedSceneIds.count, 13)

        let controller = try DesktopItemsSampleController(demoTourData: data)
        guard let demoTour = controller.demoTour else {
            XCTFail("Expected demoTour to be set")
            return
        }
        let completedSceneIds: [String]
        do {
            completedSceneIds = try demoTour.replay()
        } catch {
            print("DesktopItemsDemoTourReplayTests replay failed: \(error)")
            print("DesktopItemsDemoTourReplayTests replay error description: \(error.localizedDescription)")
            throw error
        }
        XCTAssertEqual(completedSceneIds, expectedSceneIds)

        controller.refreshTabSnapshot()
        let tabs = controller.store.state.tabs
        XCTAssertFalse(tabs.tabs.isEmpty)
        if let activeTab = tabs.activeTab {
            XCTAssertTrue(tabs.tabs.contains { $0.id == activeTab })
        }
    }
}
