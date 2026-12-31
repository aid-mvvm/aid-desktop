import SwiftUI
import AIDIOS

public struct DesktopWindow<Content: View>: Scene {
    private let title: String
    private let content: () -> Content

    public init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    public var body: some Scene {
        WindowGroup(title) {
            content()
        }
    }
}

public extension View {
    public func desktopDeepLinks(_ handle: @escaping (URL) -> Void) -> some View {
        onOpenURL(perform: handle)
    }
}
