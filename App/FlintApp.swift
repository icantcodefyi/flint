import SwiftUI
import FlintKit

@main
struct FlintApp: App {
    var body: some Scene { WindowGroup { FlintCanvas(session: FlintSession(), onSend: { _ in }) } }
}
