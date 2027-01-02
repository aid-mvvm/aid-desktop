 // DemoTourUITests drives every macOS scene and checkpoint in the shared demo tour
// fixture through the file-based control channel.
import Foundation
import XCTest

#if os(macOS)

@MainActor
final class DemoTourUITests: XCTestCase {
    private enum TourError: Error, LocalizedError {
        case missingControlDirectory
        case invalidMode(String?)
        case missingFixture
        case invalidFixture(String)
        case noMacOSScenes
        case unsupportedStep(String)
        case elementNotFound(String)
        case elementNotHittable(String)
        case textNotFound(String)
        case unexpectedState(String)
        case missingCompletedScenes(String)
        case notFinished
        case missingScene(String)
        case checkpointMismatch(expected: Set<String>, captured: Set<String>)

        var errorDescription: String? {
            switch self {
            case .missingControlDirectory:
                return "AID_DEMO_CONTROL_DIR is missing or empty"
            case .invalidMode(let value):
                return "AID_DEMO_MODE must be \"light\", \"dark\", or \"video\" (got \(value ?? "nil"))"
            case .missingFixture:
                return "demo_tour.json was not found in the test bundle"
            case .invalidFixture(let detail):
                return "demo_tour.json was invalid: \(detail)"
            case .noMacOSScenes:
                return "No macOS scenes exist in the demo tour fixture"
            case .unsupportedStep(let detail):
                return "Unsupported demo tour step: \(detail)"
            case .elementNotFound(let identifier):
                return "Element with accessibility identifier \(identifier) never appeared"
            case .elementNotHittable(let identifier):
                return "Element with accessibility identifier \(identifier) never became hittable"
            case .textNotFound(let text):
                return "Text \(text) never appeared"
            case .unexpectedState(let detail):
                return "Unexpected UI state: \(detail)"
            case .missingCompletedScenes(let scene):
                return "Scene \(scene) was not reported in completed_scenes"
            case .notFinished:
                return "Demo tour did not report finished == true"
            case .missingScene(let scene):
                return "Required scene was not visited: \(scene)"
            case .checkpointMismatch(let expected, let captured):
                return "Captured checkpoints \(captured.sorted()) differ from expected \(expected.sorted())"
            }
        }
    }

    private struct Checkpoint {
        let id: String
        let step: Int
        let caption: String?
    }

    private struct Scene {
        let id: String
        let startStep: Int
        let endStep: Int
        let platforms: [String]
        let checkpoints: [Checkpoint]
    }

    private struct Tour {
        let scenes: [Scene]
        let steps: [[String: Any]]
    }

    func testDemoTourVisitsEverySceneAndCheckpoint() throws {
        continueAfterFailure = false

        guard let controlDirectoryString = ProcessInfo.processInfo.environment["AID_DEMO_CONTROL_DIR"],
              !controlDirectoryString.isEmpty else {
            throw TourError.missingControlDirectory
        }
        let controlDirectory = URL(fileURLWithPath: controlDirectoryString)
        let mode = ProcessInfo.processInfo.environment["AID_DEMO_MODE"]
        guard let mode, ["light", "dark", "video"].contains(mode) else {
            throw TourError.invalidMode(mode)
        }

        let tour = try loadTour()
        let macOSScenes = tour.scenes.filter { $0.platforms.contains("macos") }
        guard !macOSScenes.isEmpty else {
            throw TourError.noMacOSScenes
        }

        let channel = DemoTourControlChannel(directory: controlDirectory)
        let app = XCUIApplication()
        app.launchArguments = ["--demo-tour", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment = ["AID_DEMO_CONTROL_DIR": controlDirectoryString]
        app.launch()
        app.activate()
        var windowAppeared = false
        let windowDeadline = Date().addingTimeInterval(5)
        while Date() < windowDeadline {
            if app.windows.firstMatch.exists {
                windowAppeared = true
                break
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        if !windowAppeared {
            let fileMenu = app.menuBars.menuBarItems["File"]
            if fileMenu.exists {
                fileMenu.click()
                let newWindowItem = app.menuItems["New AID Items Sample Window"]
                if newWindowItem.exists {
                    newWindowItem.click()
                } else {
                    app.typeKey("n", modifierFlags: .command)
                }
            } else {
                app.typeKey("n", modifierFlags: .command)
            }
            let retryDeadline = Date().addingTimeInterval(5)
            while Date() < retryDeadline {
                if app.windows.firstMatch.exists {
                    windowAppeared = true
                    break
                }
                Thread.sleep(forTimeInterval: 0.25)
            }
        }
        if !windowAppeared {
            logMissingElement("Application window never appeared", in: app)
            throw TourError.elementNotFound("application window")
        }

        _ = try channel.waitForNextStep(0)
        if mode == "video" {
            try channel.requestVideoStart()
        }

        var visitedScenes: [String] = []
        var capturedCheckpoints: Set<String> = []
        var capturedScreenshots: [String] = []
        var previousListKind: String?

        for scene in macOSScenes {
            guard scene.endStep >= scene.startStep, scene.endStep <= tour.steps.count else {
                throw TourError.invalidFixture("scene \(scene.id) has invalid step range \(scene.startStep)..<\(scene.endStep)")
            }
            for stepIndex in scene.startStep..<scene.endStep {
                guard stepIndex < tour.steps.count else {
                    throw TourError.invalidFixture("step \(stepIndex) is out of range")
                }
                let step = tour.steps[stepIndex]
                try performStep(step, at: stepIndex, app: app, channel: channel, previousListKind: previousListKind)
                _ = try channel.waitForNextStep(stepIndex + 1)
                if let input = step["input"] as? [String: Any],
                   input["kind"] as? String == "event",
                   let event = input["event"] as? [String: Any],
                   event["kind"] as? String == "open_deep_link" {
                    let windowCount = app.windows.allElementsBoundByIndex.filter { $0.title == "AID Items Sample" }.count
                    if windowCount != 1 {
                        logMissingElement("Expected exactly one window titled \"AID Items Sample\" after deep link, found \(windowCount)", in: app)
                        throw TourError.unexpectedState("Expected exactly one window titled \"AID Items Sample\" after deep link at step \(stepIndex), found \(windowCount)")
                    }
                }
                try verifyExpectedState(step, at: stepIndex, app: app, isCheckpoint: scene.checkpoints.contains { $0.step == stepIndex })

                if let checkpoint = scene.checkpoints.first(where: { $0.step == stepIndex }) {
                    if mode == "video" {
                        Thread.sleep(forTimeInterval: 0.8)
                    } else {
                        Thread.sleep(forTimeInterval: 0.6)
                        let filename = "macos-\(scene.id)-\(checkpoint.id)-\(mode).png"
                        try channel.requestScreenshot(filename: filename)
                        capturedScreenshots.append(filename)
                        capturedCheckpoints.insert("\(scene.id).\(checkpoint.id)")
                    }
                }
                previousListKind = expectedListKind(for: step)
            }

            let status = try channel.readStatus()
            guard status.completedScenes.contains(scene.id) else {
                throw TourError.missingCompletedScenes(scene.id)
            }
            visitedScenes.append(scene.id)
        }

        if mode == "video" {
            Thread.sleep(forTimeInterval: 1.0)
            try channel.requestVideoEnd()
        }

        let finalStatus = try channel.readStatus()
        guard finalStatus.finished else {
            throw TourError.notFinished
        }
        for scene in macOSScenes where !visitedScenes.contains(scene.id) {
            throw TourError.missingScene(scene.id)
        }
        if mode != "video" {
            let expectedCheckpoints = Set(macOSScenes.flatMap { scene in
                scene.checkpoints.map { "\(scene.id).\($0.id)" }
            })
            guard capturedCheckpoints == expectedCheckpoints else {
                throw TourError.checkpointMismatch(expected: expectedCheckpoints, captured: capturedCheckpoints)
            }
        }

        let completion: [String: Any] = [
            "mode": mode,
            "scenes": visitedScenes,
            "screenshots": mode == "video" ? [] : capturedScreenshots
        ]
        try channel.writeJSONAtomically(
            completion,
            to: controlDirectory.appendingPathComponent("completed-\(mode).json")
        )
    }

    // MARK: - Fixture loading

    private func loadTour() throws -> Tour {
        guard let url = Bundle(for: DemoTourUITests.self).url(forResource: "demo_tour", withExtension: "json") else {
            throw TourError.missingFixture
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw TourError.invalidFixture(error.localizedDescription)
        }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TourError.invalidFixture("top-level value is not a JSON object")
        }
        guard (root["schema_version"] as? Int) == 1, (root["tour_version"] as? Int) == 1 else {
            throw TourError.invalidFixture("schema_version and tour_version must both be 1")
        }
        guard let rawScenes = root["scenes"] as? [[String: Any]],
              let steps = root["steps"] as? [[String: Any]] else {
            throw TourError.invalidFixture("missing scenes or steps arrays")
        }
        var scenes: [Scene] = []
        for raw in rawScenes {
            guard let id = raw["id"] as? String,
                  let startStep = raw["start_step"] as? Int,
                  let endStep = raw["end_step"] as? Int,
                  let platforms = raw["platforms"] as? [String] else {
                throw TourError.invalidFixture("scene is missing id, start_step, end_step, or platforms")
            }
            var checkpoints: [Checkpoint] = []
            for rawCheckpoint in (raw["checkpoints"] as? [[String: Any]]) ?? [] {
                guard let checkpointId = rawCheckpoint["id"] as? String,
                      let step = rawCheckpoint["step"] as? Int else {
                    throw TourError.invalidFixture("checkpoint in scene \(id) is missing id or step")
                }
                checkpoints.append(Checkpoint(id: checkpointId, step: step, caption: rawCheckpoint["caption"] as? String))
            }
            scenes.append(Scene(id: id, startStep: startStep, endStep: endStep, platforms: platforms, checkpoints: checkpoints))
        }
        return Tour(scenes: scenes, steps: steps)
    }

    // MARK: - Step performance

    private func performStep(
        _ step: [String: Any],
        at stepIndex: Int,
        app: XCUIApplication,
        channel: DemoTourControlChannel,
        previousListKind: String?
    ) throws {
        guard let input = step["input"] as? [String: Any],
              let kind = input["kind"] as? String else {
            throw TourError.unsupportedStep("step \(stepIndex) has no input kind")
        }
        switch kind {
        case "event":
            guard let event = input["event"] as? [String: Any],
                  let eventKind = event["kind"] as? String else {
                throw TourError.unsupportedStep("event at step \(stepIndex) has no event kind")
            }
            switch eventKind {
            case "load_list":
                if previousListKind == "error" {
                    try clickHittable(identifier: "demo.items.retry", in: app)
                } else {
                    try clickHittable(identifier: "demo.items.refresh", in: app)
                }
            case "open_item":
                guard let itemId = event["item_id"] as? String else {
                    throw TourError.unsupportedStep("open_item at step \(stepIndex) has no item_id")
                }
                if existsAndHittable(identifier: "demo.items.item.\(itemId)", in: app) {
                    try clickHittable(identifier: "demo.items.item.\(itemId)", in: app)
                } else if existsAndHittable(identifier: "demo.tabs.\(itemId)", in: app) {
                    try clickHittable(identifier: "demo.tabs.\(itemId)", in: app)
                } else {
                    try channel.sendScriptedCommand(step: stepIndex)
                }
            case "load_detail":
                try clickHittable(identifier: "demo.items.retry", in: app)
            case "back":
                let matches = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", "demo.navigation.back"))
                var clicked = false
                for index in 0..<matches.count {
                    let candidate = matches.element(boundBy: index)
                    if candidate.exists && candidate.isEnabled && candidate.isHittable {
                        candidate.click()
                        clicked = true
                        break
                    }
                }
                if !clicked {
                    try channel.sendScriptedCommand(step: stepIndex)
                }
            case "select_tab":
                guard let tabId = parseTabId(event["tab_id"]) else {
                    throw TourError.unsupportedStep("select_tab at step \(stepIndex) has no tab_id")
                }
                if tabId == "home" {
                    try clickHittable(identifier: "demo.tabs.home", in: app)
                } else if tabId.hasPrefix("item:") {
                    try clickHittable(identifier: "demo.tabs.\(String(tabId.dropFirst("item:".count)))", in: app)
                } else {
                    try clickHittable(identifier: "demo.tabs.\(tabId)", in: app)
                }
            case "navigate":
                guard let action = event["action"] as? [String: Any],
                      let actionKind = action["kind"] as? String else {
                    throw TourError.unsupportedStep("navigate at step \(stepIndex) has no action kind")
                }
                switch actionKind {
                case "present_modal":
                    try channel.sendScriptedCommand(step: stepIndex)
                case "dismiss_modal":
                    try clickHittable(identifier: "demo.modal.dismiss", in: app)
                case "push", "reorder_tab":
                    try channel.sendScriptedCommand(step: stepIndex)
                default:
                    throw TourError.unsupportedStep("navigate action \(actionKind) at step \(stepIndex)")
                }
            case "open_deep_link":
                guard let url = event["url"] as? String else {
                    throw TourError.unsupportedStep("open_deep_link at step \(stepIndex) has no url")
                }
                try channel.requestDeepLink(url: url)
            case "close_tab", "reorder_tab":
                try channel.sendScriptedCommand(step: stepIndex)
            default:
                throw TourError.unsupportedStep("\(eventKind) at step \(stepIndex)")
            }
        case "api_response", "effect_result", "save_tabs", "restore_saved_tabs", "dispatch_with_observer":
            try channel.sendScriptedCommand(step: stepIndex)
        default:
            throw TourError.unsupportedStep("\(kind) at step \(stepIndex)")
        }
    }

    private func parseTabId(_ value: Any?) -> String? {
        if let string = value as? String {
            return string
        }
        guard let dict = value as? [String: Any] else { return nil }
        if let itemId = dict["item_id"] as? String {
            return "item:\(itemId)"
        }
        if let kind = dict["kind"] as? String, kind == "item" {
            if let itemId = dict["item_id"] as? String { return "item:\(itemId)" }
            if let id = dict["id"] as? String { return "item:\(id)" }
        }
        if let value = dict["value"] as? String { return value }
        if let id = dict["id"] as? String { return id }
        if let tabId = dict["tab_id"] as? String { return tabId }
        return nil
    }

    // MARK: - Expected-state verification

    private func expectedListKind(for step: [String: Any]) -> String? {
        guard let list = expectedListState(for: step) else { return nil }
        return list["kind"] as? String
    }

    private func expectedListState(for step: [String: Any]) -> [String: Any]? {
        if let state = step["expected"] as? [String: Any],
           let nested = state["state"] as? [String: Any],
           let list = nested["list"] as? [String: Any] {
            return list
        }
        if let expected = step["expected"] as? [String: Any],
           let list = expected["list"] as? [String: Any] {
            return list
        }
        return nil
    }

    private func expectedDetailState(for step: [String: Any]) -> [String: Any]? {
        if let state = step["expected"] as? [String: Any],
           let nested = state["state"] as? [String: Any],
           let detail = nested["detail"] as? [String: Any] {
            return detail
        }
        if let expected = step["expected"] as? [String: Any],
           let detail = expected["detail"] as? [String: Any] {
            return detail
        }
        return nil
    }

    private func expectedNavigation(for step: [String: Any]) -> [String: Any]? {
        if let state = step["expected"] as? [String: Any],
           let nested = state["state"] as? [String: Any],
           let navigation = nested["navigation"] as? [String: Any] {
            return navigation
        }
        if let expected = step["expected"] as? [String: Any],
           let navigation = expected["navigation"] as? [String: Any] {
            return navigation
        }
        return nil
    }

    private func verifyExpectedState(_ step: [String: Any], at stepIndex: Int, app: XCUIApplication, isCheckpoint: Bool) throws {
        guard let navigation = expectedNavigation(for: step) else {
            throw TourError.unexpectedState("step \(stepIndex) has no expected navigation")
        }
        try verifyTabs(navigation: navigation, at: stepIndex, app: app)
        let modals = (navigation["modals"] as? [[String: Any]]) ?? []
        if !modals.isEmpty {
            try waitForExistence(identifier: "demo.modal", in: app)
            try waitForExistence(identifier: "demo.modal.dismiss", in: app)
        } else {
            try waitForNonExistence(identifier: "demo.modal.dismiss", in: app)
        }

        let activeTabValue: String? = {
            guard let expected = step["expected"] as? [String: Any],
                  let state = expected["state"] as? [String: Any],
                  let tabs = state["tabs"] as? [String: Any],
                  let activeTab = tabs["active_tab"] else {
                return nil
            }
            if let value = activeTab as? String {
                return value
            }
            if let dict = activeTab as? [String: Any], let value = dict["value"] as? String {
                return value
            }
            return nil
        }()
        if activeTabValue == nil || activeTabValue == "home" {
            try verifyList(app: app, step: step, stepIndex: stepIndex)
            return
        }
        let activeRoute: [String: Any]?
        if let lastModal = modals.last,
           let stack = lastModal["stack"] as? [[String: Any]],
           let last = stack.last {
            activeRoute = last
        } else if let stack = navigation["active_stack"] as? [[String: Any]] {
            activeRoute = stack.last
        } else {
            activeRoute = nil
        }
        if let activeTabValue, activeTabValue.hasPrefix("item:") {
            let itemId = String(activeTabValue.dropFirst("item:".count))
            if let route = activeRoute, route["kind"] as? String == "detail" {
                try verifyDetail(app: app, step: step, stepIndex: stepIndex, route: route, isCheckpoint: isCheckpoint)
            } else {
                try verifyDetail(app: app, step: step, stepIndex: stepIndex, route: ["kind": "detail", "item_id": itemId], isCheckpoint: isCheckpoint)
            }
            return
        }
        guard let route = activeRoute, let routeKind = route["kind"] as? String else {
            throw TourError.unexpectedState("step \(stepIndex) has no active route")
        }
        switch routeKind {
        case "list":
            try verifyList(app: app, step: step, stepIndex: stepIndex)
        case "detail":
            try verifyDetail(app: app, step: step, stepIndex: stepIndex, route: route, isCheckpoint: isCheckpoint)
        default:
            throw TourError.unexpectedState("step \(stepIndex) has unknown route kind \(routeKind)")
        }
    }

    private func verifyTabs(navigation: [String: Any], at stepIndex: Int, app: XCUIApplication) throws {
        for key in ["tabs", "open_tabs", "document_tabs"] {
            guard let tabs = navigation[key] as? [Any] else { continue }
            for tab in tabs {
                guard let identifier = tabIdentifier(for: tab) else { continue }
                try waitForExistence(identifier: identifier, in: app)
            }
            return
        }
    }

    private func tabIdentifier(for tab: Any) -> String? {
        if let string = tab as? String {
            return "demo.tabs.\(string)"
        }
        guard let dict = tab as? [String: Any] else { return nil }
        if let id = dict["id"] as? String { return "demo.tabs.\(id)" }
        if let itemId = dict["item_id"] as? String { return "demo.tabs.\(itemId)" }
        if let kind = dict["kind"] as? String {
            if kind == "home" { return "demo.tabs.home" }
            if kind == "item", let itemId = dict["item_id"] as? String { return "demo.tabs.\(itemId)" }
        }
        if let value = dict["value"] as? String { return "demo.tabs.\(value)" }
        if let tabId = dict["tab_id"] as? String { return "demo.tabs.\(tabId)" }
        return nil
    }

    private func verifyList(app: XCUIApplication, step: [String: Any], stepIndex: Int) throws {
        try waitForExistence(identifier: "demo.items.list", in: app)
        guard let list = expectedListState(for: step), let kind = list["kind"] as? String else {
            throw TourError.unexpectedState("step \(stepIndex) has no expected list state")
        }
        switch kind {
        case "loaded":
            for item in (list["items"] as? [[String: Any]]) ?? [] {
                guard let id = item["id"] as? String else {
                    throw TourError.unexpectedState("loaded list item at step \(stepIndex) has no id")
                }
                if let title = item["title"] as? String {
                    try waitForItemLabel(identifier: "demo.items.item.\(id)", title: title, in: app)
                } else {
                    try waitForExistence(identifier: "demo.items.item.\(id)", in: app)
                }
            }
        case "empty":
            try waitForText("No Items", in: app)
        case "error":
            if let message = list["message"] as? String {
                try waitForText(message, in: app)
            }
        case "loading":
            try waitForText("Loading items...", in: app)
        case "idle":
            break
        default:
            throw TourError.unexpectedState("step \(stepIndex) has unknown list kind \(kind)")
        }
    }

    private func verifyDetail(app: XCUIApplication, step: [String: Any], stepIndex: Int, route: [String: Any], isCheckpoint: Bool) throws {
        let routeItemId = route["item_id"] as? String
        let detail = expectedDetailState(for: step)
        let detailKind = detail?["kind"] as? String
        let detailItemId = (detail?["item"] as? [String: Any])?["id"] as? String ?? detail?["item_id"] as? String
        let matchesRoute = routeItemId == nil || detailItemId == nil || detailItemId == routeItemId

        switch detailKind {
        case "loaded" where matchesRoute:
            guard let item = detail?["item"] as? [String: Any], let title = item["title"] as? String else {
                throw TourError.unexpectedState("loaded detail at step \(stepIndex) has no item title")
            }
            try waitForText(title, in: app)
            if isCheckpoint, let body = item["body"] as? String, !body.isEmpty {
                try waitForText(body, in: app)
            }
        case "loading" where matchesRoute:
            try waitForText("Loading item details...", in: app)
        case "error" where matchesRoute:
            guard let message = detail?["message"] as? String else {
                throw TourError.unexpectedState("error detail at step \(stepIndex) has no message")
            }
            try waitForText(message, in: app)
        case "idle", nil:
            guard let fallback = fallbackTitle(for: routeItemId, in: step) else {
                throw TourError.unexpectedState("step \(stepIndex) has no verifiable detail state")
            }
            try waitForText(fallback, in: app)
        default:
            if let fallback = fallbackTitle(for: routeItemId, in: step) {
                try waitForText(fallback, in: app)
            } else if let title = (detail?["item"] as? [String: Any])?["title"] as? String {
                try waitForText(title, in: app)
            } else {
                throw TourError.unexpectedState("step \(stepIndex) has no verifiable detail state")
            }
        }
    }

    private func fallbackTitle(for itemId: String?, in step: [String: Any]) -> String? {
        guard let itemId, let list = expectedListState(for: step) else { return nil }
        for item in (list["items"] as? [[String: Any]]) ?? [] where item["id"] as? String == itemId {
            return item["title"] as? String
        }
        return nil
    }

    // MARK: - Element helpers

    private func logMissingElement(_ description: String, in app: XCUIApplication) {
        print("DemoTourUITests: \(description)\nAccessibility tree:\n\(app.debugDescription)")
    }

    private func element(identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", identifier)).firstMatch
    }

    private func existsAndHittable(identifier: String, in app: XCUIApplication) -> Bool {
        let matches = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", identifier))
        for index in 0..<matches.count {
            let candidate = matches.element(boundBy: index)
            if candidate.exists && candidate.isHittable {
                return true
            }
        }
        return false
    }

    private func waitForExistence(identifier: String, in app: XCUIApplication, timeout: TimeInterval = 10) throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element(identifier: identifier, in: app).exists {
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        logMissingElement("Element with accessibility identifier \(identifier) never appeared", in: app)
        throw TourError.elementNotFound(identifier)
    }

    private func waitForNonExistence(identifier: String, in app: XCUIApplication, timeout: TimeInterval = 10) throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element(identifier: identifier, in: app).exists {
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        logMissingElement("Expected element with accessibility identifier \(identifier) to disappear", in: app)
        throw TourError.elementNotFound("expected \(identifier) to disappear")
    }

    private func waitForItemLabel(identifier: String, title: String, in app: XCUIApplication, timeout: TimeInterval = 10) throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let matches = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", identifier))
            for index in 0..<matches.count {
                let candidate = matches.element(boundBy: index)
                if candidate.exists && (candidate.label == title || candidate.label.hasPrefix(title + ", ")) {
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        logMissingElement("Element with accessibility identifier \(identifier) with label \(title) never appeared", in: app)
        throw TourError.textNotFound(title)
    }

    private func waitForText(_ text: String, in app: XCUIApplication, timeout: TimeInterval = 10) throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let matches = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR value == %@ OR title == %@", text, text, text))
            if matches.firstMatch.exists {
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        logMissingElement("Text \(text) never appeared", in: app)
        throw TourError.textNotFound(text)
    }

    private func clickHittable(identifier: String, in app: XCUIApplication, timeout: TimeInterval = 10) throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let matches = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", identifier))
            for index in 0..<matches.count {
                let candidate = matches.element(boundBy: index)
                if candidate.exists && candidate.isHittable {
                    candidate.click()
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        if !element(identifier: identifier, in: app).exists {
            logMissingElement("Element with accessibility identifier \(identifier) never appeared", in: app)
            throw TourError.elementNotFound(identifier)
        }
        logMissingElement("Element with accessibility identifier \(identifier) never became hittable", in: app)
        throw TourError.elementNotHittable(identifier)
    }
}
#endif
