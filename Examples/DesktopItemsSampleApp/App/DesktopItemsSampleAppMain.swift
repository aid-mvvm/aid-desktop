import AppKit
import SwiftUI
import AIDDesktop
import DesktopItemsSampleApp

final class DemoTourAppDelegate: NSObject, NSApplicationDelegate {
    private var isDemoTour: Bool {
        ProcessInfo.processInfo.arguments.contains("--demo-tour")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard isDemoTour else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        DispatchQueue.main.async {
            NSApp.unhide(nil)
            for window in NSApp.windows {
                if window.isMiniaturized {
                    window.deminaturize(nil)
                }
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    func applicationShouldRestoreApplicationState(_ sender: NSApplication) -> Bool {
        guard isDemoTour else { return true }
        return false
    }

    func applicationShouldSaveApplicationState(_ sender: NSApplication) -> Bool {
        guard isDemoTour else { return true }
        return false
    }
}

@main
struct DesktopItemsSampleAppMain: App {
    @NSApplicationDelegateAdaptor(DemoTourAppDelegate.self) private var appDelegate
    private let controller: DesktopItemsSampleController?
    private let errorMessage: String?

    init() {
        if ProcessInfo.processInfo.arguments.contains("--demo-tour") {
            do {
                controller = try DesktopItemsSampleController.makeDemoTour()
                errorMessage = nil
            } catch {
                controller = nil
                errorMessage = "Demo tour could not be started: \(error.localizedDescription)"
            }
        } else {
            do {
                controller = try DesktopItemsSampleController()
                errorMessage = nil
            } catch {
                controller = nil
                errorMessage = "The sample app could not be started: \(error.localizedDescription)"
            }
        }
    }

    var body: some Scene {
        DesktopWindow("AID Items Sample") {
            if let controller {
                DesktopItemsRootView(controller: controller)
                    .frame(width: 1024, height: 680)
                    .desktopDeepLinks { url in
                        try? controller.openDeepLink(url)
                    }
            } else {
                Text(errorMessage ?? "The sample app could not be started.")
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(24)
            }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 1024, height: 680)
        .commands {
            if let controller {
                DesktopBackCommands(navigation: controller.navigation)
                DesktopTabCommands(workspace: controller.tabs)
            }
        }
    }
}
