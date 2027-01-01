import AIDDesktop
import SampleClientCoreBindings

public enum DesktopItemsTabMapping {
    public static func snapshot(from workspace: ItemsTabWorkspace) -> DesktopTabWorkspaceSnapshot {
        let tabs: [DesktopTabItem] = workspace.tabs.compactMap { tab in
            guard let identifier = DesktopTabID(tab.id.value) else {
                return nil
            }
            return DesktopTabItem(
                identifier: identifier,
                title: tab.title,
                isPinnedHome: tab.pinned
            )
        }

        let activeTabID: DesktopTabID? = workspace.activeTab.flatMap { activeTab in
            DesktopTabID(activeTab.value)
        }

        return DesktopTabWorkspaceSnapshot(
            tabs: tabs,
            activeTabID: activeTabID,
            allowsNewTab: false
        )
    }

    public static func event(
        for stripEvent: DesktopTabWorkspaceEvent,
        in workspace: ItemsTabWorkspace
    ) -> ItemsEvent? {
        switch stripEvent {
        case .createNewTab:
            return nil
        case .select(let id):
            return .selectTab(tabId: TabId(value: id.rawValue))
        case .close(let id):
            return .closeTab(tabId: TabId(value: id.rawValue))
        case .reorder(let id, toIndex: let toIndex):
            guard toIndex >= 0 else { return nil }
            return .reorderTab(tabId: TabId(value: id.rawValue), toIndex: UInt32(toIndex))
        case .selectNext:
            return .selectNextTab
        case .selectPrevious:
            return .selectPreviousTab
        case .selectPosition(let position):
            let index = position - 1
            guard workspace.tabs.indices.contains(index) else { return nil }
            return .selectTab(tabId: workspace.tabs[index].id)
        }
    }
}
