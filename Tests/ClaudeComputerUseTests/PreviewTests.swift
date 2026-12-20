import SwiftUI
import Testing

@testable import ClaudeComputerUse

// Opt-in layout inspection. Only the detached SwiftUI view is drawn, never a display or a user window.
@MainActor struct PreviewTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_DEMO_PREVIEWS"] == "1"))
    func renderSandbox() async throws {
        _ = NSApplication.shared
        let model = Console()
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(".build")
        func render(_ label: String) throws {
            let host = NSHostingView(
                rootView: Workspace(model: model).frame(width: 960, height: 660).background(
                    Color(nsColor: .windowBackgroundColor)))
            host.frame = CGRect(x: 0, y: 0, width: 960, height: 660)
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let bytes = try #require(bitmap.representation(using: .png, properties: [:]))
            try bytes.write(to: folder.appendingPathComponent(label + ".png"))
            #expect(bytes.count > 10000)
        }
        try render("sandbox")
        model.start()
        let session = try #require(model.session)
        for _ in 0..<3 { await session.approve(session.ticket)?.value }
        try render("review")
        model.reset()
        model.live = true
        try render("setup")
        model.provider = .api
        try render("api-setup")
    }
}
