import SwiftUI

// MARK: - DesktopTabStrip

/// Opt-in, SwiftUI-only tab strip for the macOS wrapper.
///
/// Renders `workspace.snapshot` directly: the pinned home tab (no close
/// button), document tabs with titles and close buttons, and a highlight
/// for the active tab. The view stores no tab order and no navigation
/// state — selecting, closing, and reordering all go through
/// `DesktopTabWorkspace`, which forwards events to the app. The displayed
/// order always comes from the next snapshot supplied by the app.
///
/// Use it directly as a view, or opt a window in via the
/// `desktopTabStrip(_:)` toolbar modifier, which places it in the title
/// bar using a `.principal` toolbar item. Apps that do not opt in keep
/// their current window behavior unchanged. Native `NSWindow` tabbing
/// is not used.
@MainActor
public struct DesktopTabStrip: View {
    @ObservedObject private var workspace: DesktopTabWorkspace

    /// Transient drag highlighting only. This never changes the stored
    /// order; the order is re-read from `workspace.snapshot` on render.
    @State private var dropTargetID: DesktopTabID?

    public init(workspace: DesktopTabWorkspace) {
        self.workspace = workspace
    }

    public var body: some View {
        let snapshot = workspace.snapshot
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(snapshot.tabs.enumerated()), id: \.element.identifier) { index, item in
                    TabChip(
                        item: item,
                        index: index,
                        isActive: snapshot.activeTabID == item.identifier,
                        isDropTargeted: dropTargetID == item.identifier,
                        onSelect: { _ = workspace.selectTab(item.identifier) },
                        onClose: item.isPinnedHome ? nil : { _ = workspace.closeTab(item.identifier) },
                        onDrop: { draggedID in
                            _ = workspace.reorderTab(draggedID, toIndex: index)
                        },
                        onDropTargetedChange: { isTargeted in
                            dropTargetID = isTargeted ? item.identifier : nil
                        }
                    )
                }

                if snapshot.allowsNewTab {
                    Button {
                        _ = workspace.createNewTab()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New Tab")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .frame(maxHeight: 32)
    }
}

private struct TabChip: View {
    let item: DesktopTabItem
    let index: Int
    let isActive: Bool
    let isDropTargeted: Bool
    let onSelect: () -> Void
    let onClose: (() -> Void)?
    let onDrop: (DesktopTabID) -> Void
    let onDropTargetedChange: (Bool) -> Void

    private var accessibilityIdentifier: String {
        if item.isPinnedHome {
            return "demo.tabs.home"
        }
        let raw = item.identifier.rawValue
        if raw.hasPrefix("item:") {
            let suffix = String(raw.dropFirst("item:".count))
            if !suffix.isEmpty {
                return "demo.tabs.\(suffix)"
            }
        }
        return "demo.tabs.\(raw)"
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                Text(item.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .buttonStyle(.plain)

            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close \(item.title)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            isActive ? Color.accentColor.opacity(0.18)
                : (isDropTargeted ? Color.secondary.opacity(0.25) : Color.clear),
            in: Capsule()
        )
        .foregroundStyle(isActive ? Color.accentColor : .primary)
        .contentShape(Capsule())
        .accessibilityIdentifier(accessibilityIdentifier)
        .accessibilityLabel(item.title)
        .onTapGesture(perform: onSelect)
        // Only document tabs are draggable; the pinned home tab stays put.
        // The workspace clamps the destination index and rejects moves
        // of the pinned home tab, so the view need not validate order.
        .modifier(DraggableTabModifier(isEnabled: onClose != nil, identifier: item.identifier))
        .onDrop(of: [.text], isTargeted: Binding(
            get: { isDropTargeted },
            set: { onDropTargetedChange($0) }
        )) { providers in
            guard let provider = providers.first else { return false }
            provider.loadObject(ofClass: NSString.self) { object, _ in
                guard let raw = object as? NSString,
                      let draggedID = DesktopTabID(raw as String),
                      draggedID != item.identifier else { return }
                Task { @MainActor in
                    onDrop(draggedID)
                }
            }
            return true
        }
    }
}

private struct DraggableTabModifier: ViewModifier {
    let isEnabled: Bool
    let identifier: DesktopTabID

    func body(content: Content) -> some View {
        if isEnabled {
            content.draggable(identifier.rawValue)
        } else {
            content
        }
    }
}

// MARK: - Toolbar opt-in

/// Places `DesktopTabStrip` in the window title bar via a `.principal`
/// toolbar item. Apps opt in explicitly; windows without the modifier
/// are unchanged.
public struct DesktopTabStripModifier: ViewModifier {
    private let workspace: DesktopTabWorkspace

    public init(workspace: DesktopTabWorkspace) {
        self.workspace = workspace
    }

    public func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .principal) {
                DesktopTabStrip(workspace: workspace)
            }
        }
    }
}

public extension View {
    /// Opt this view's window into the SwiftUI title-bar tab strip.
    public func desktopTabStrip(_ workspace: DesktopTabWorkspace) -> some View {
        modifier(DesktopTabStripModifier(workspace: workspace))
    }
}

// MARK: - DesktopTabCommands

/// Keyboard commands for `DesktopTabWorkspace`.
///
/// Command-[ back is intentionally not handled here: it remains the
/// existing `DesktopBackCommands` behavior. The app should pass the
/// *active tab's* `DesktopNavigation` to `DesktopBackCommands` so that
/// back acts on the active tab, not on a shared or stale navigation
/// state. Most commands forward tab events to the workspace; Command-W
/// goes through `DesktopTabCloseShortcutHandler`, which falls back to
/// the standard close-window action when there is no closable document
/// tab (for example, when the pinned home tab is active).
@MainActor
public struct DesktopTabCommands: Commands {
    @ObservedObject private var workspace: DesktopTabWorkspace

    public init(workspace: DesktopTabWorkspace) {
        self.workspace = workspace
    }

    public var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button("New Tab") {
                _ = workspace.createNewTab()
            }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(!workspace.snapshot.allowsNewTab)

            Button(workspace.activeItem?.isPinnedHome == false && workspace.activeItem != nil ? "Close Tab" : "Close Window") {
                DesktopTabCloseShortcutHandler(
                    workspace: workspace,
                    fallback: DesktopTabCloseShortcutHandler.defaultFallback
                ).handle()
            }
            .keyboardShortcut("w", modifiers: .command)

            Button("Next Tab") {
                _ = workspace.selectNextTab()
            }
            .keyboardShortcut(.tab, modifiers: .control)

            Button("Previous Tab") {
                _ = workspace.selectPreviousTab()
            }
            .keyboardShortcut(.tab, modifiers: [.control, .shift])

            Button("Next Tab") {
                _ = workspace.selectNextTab()
            }
            .keyboardShortcut("]", modifiers: [.command, .shift])

            Button("Previous Tab") {
                _ = workspace.selectPreviousTab()
            }
            .keyboardShortcut("[", modifiers: [.command, .shift])

            Button("Tab 1") { _ = workspace.selectTab(atPosition: 1) }
                .keyboardShortcut("1", modifiers: .command)
            Button("Tab 2") { _ = workspace.selectTab(atPosition: 2) }
                .keyboardShortcut("2", modifiers: .command)
            Button("Tab 3") { _ = workspace.selectTab(atPosition: 3) }
                .keyboardShortcut("3", modifiers: .command)
            Button("Tab 4") { _ = workspace.selectTab(atPosition: 4) }
                .keyboardShortcut("4", modifiers: .command)
            Button("Tab 5") { _ = workspace.selectTab(atPosition: 5) }
                .keyboardShortcut("5", modifiers: .command)
            Button("Tab 6") { _ = workspace.selectTab(atPosition: 6) }
                .keyboardShortcut("6", modifiers: .command)
            Button("Tab 7") { _ = workspace.selectTab(atPosition: 7) }
                .keyboardShortcut("7", modifiers: .command)
            Button("Tab 8") { _ = workspace.selectTab(atPosition: 8) }
                .keyboardShortcut("8", modifiers: .command)
            Button("Tab 9") { _ = workspace.selectTab(atPosition: 9) }
                .keyboardShortcut("9", modifiers: .command)
        }
    }
}

// MARK: - DesktopTabContainer

/// Shows the content for the workspace's active tab.
///
/// The content builder receives the active `DesktopTabItem`. Each tab's
/// content is expected to render its own navigation stack with the
/// existing `DesktopNavigationView`, backed by that tab's own
/// `DesktopNavigation`. The container creates no navigation state and
/// keeps no per-tab state of its own; when there is no active tab it
/// renders nothing.
@MainActor
public struct DesktopTabContainer<Content: View>: View {
    @ObservedObject private var workspace: DesktopTabWorkspace
    private let content: (DesktopTabItem) -> Content

    public init(
        workspace: DesktopTabWorkspace,
        @ViewBuilder content: @escaping (DesktopTabItem) -> Content
    ) {
        self.workspace = workspace
        self.content = content
    }

    public var body: some View {
        if let activeItem = workspace.activeItem {
            content(activeItem)
        } else {
            EmptyView()
        }
    }
}
