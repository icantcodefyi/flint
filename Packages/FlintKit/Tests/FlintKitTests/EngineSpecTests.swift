import Foundation
import OpenUI
import Testing
@testable import FlintKit

enum ResourcePaths {
    static let package = URL(filePath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let resources = package.appending(path: "Sources/FlintKit/Resources")
}

@MainActor
@Test func flintLibrarySpec() throws {
    let file = ResourcePaths.resources.appending(path: "spec.json")
    if ProcessInfo.processInfo.environment["OPENUI_UPDATE_SPEC"] == "1" {
        try OpenUI.exportSpec(FlintLibrary.library, to: file)
    } else {
        try #require(FileManager.default.fileExists(atPath: file.path), "Run scripts/gen-prompt.sh")
        try OpenUI.checkSpec(FlintLibrary.library, at: file)
    }
}

@Test func bundledPrompt() {
    let prompt = FlintPrompt.system(for: FlintContext(surface: .messages, draft: "Shall we go?",
        localeIdentifier: "en_IN", timeZoneIdentifier: "Asia/Kolkata", now: Date(timeIntervalSince1970: 0),
        place: "Bengaluru"))
    #expect(prompt.contains("## Component Signatures"))
    #expect(prompt.contains("monid_run"))
    #expect(prompt.contains("Reply(text:"))
    #expect(prompt.contains("1970-01-01 05:30 +0530"))
    #expect(prompt.contains("INR") && prompt.contains("Bengaluru") && prompt.contains("iMessage"))
    #expect(prompt.contains("Shall we go?"))
}
