#if canImport(AppKit)
import AppKit
#endif

/// Handles Command-W for windows that may have opted into the tab strip.
///
/// When a `DesktopTabWorkspace` is present and its active tab is a
/// closable document tab, only the close-tab event is sent through the
/// workspace. In every other case — no tab strip (`nil` workspace),
/// no active tab, or the pinned home tab — the injectable fallback
/// performs the standard macOS close-window action exactly once and
/// no close-tab event is sent.
@MainActor
public struct DesktopTabCloseShortcutHandler {
    public let workspace: DesktopTabWorkspace?
    public let fallback: () -> Void

    public init(workspace: DesktopTabWorkspace?, fallback: @escaping () -> Void) {
        self.workspace = workspace
        self.fallback = fallback
    }

    /// Whether handling this shortcut would close a document tab.
    public var closesDocumentTab: Bool {
        guard let workspace, let activeItem = workspace.activeItem else { return false }
        return !activeItem.isPinnedHome
    }

    public func handle() {
        guard closesDocumentTab, let workspace, let activeItem = workspace.activeItem else {
            fallback()
            return
        }
        _ = workspace.closeTab(activeItem.identifier)
    }

    /// Standard macOS close-window fallback, as performed by the File
    /// menu Close command: send `performClose:` with a `nil` target
    /// so the action follows the responder chain from the key window.
    public static var defaultFallback: () -> Void {
        {
            #if canImport(AppKit)
            _ = NSApplication.shared.sendAction(
                #selector(NSWindow.performClose(_:)),
                to: nil,
                from: nil
            )
            #endif
        }
    }
}
