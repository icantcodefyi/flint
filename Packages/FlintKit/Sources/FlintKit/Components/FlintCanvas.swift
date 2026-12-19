import OpenUI
import SwiftUI

// Placeholder so every target builds. The Components agent replaces this file.
/// A screen.
@OpenUIComponent
struct Screen: View {
    var title: String
    var body: some View { Text(title).font(.headline) }
}

public enum FlintLibrary {
    public static let library = OpenUILibrary(root: Screen.self, components: [Screen.self])
}

public struct FlintCanvas: View {
    @Bindable var session: FlintSession
    let onSend: (FlintOutgoing) -> Void
    public init(session: FlintSession, onSend: @escaping (FlintOutgoing) -> Void) {
        self.session = session; self.onSend = onSend
    }
    public var body: some View {
        OpenUIView(session.program.isEmpty ? "root = Screen(\"Flint\")" : session.program,
                   isStreaming: session.isStreaming, state: $session.state)
            .openUILibrary(FlintLibrary.library)
    }
}
