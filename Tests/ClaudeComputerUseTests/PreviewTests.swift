import SwiftUI
import Testing

@testable import ClaudeComputerUse

// Detached test surfaces, generated content only. No display or external windows are captured.
@MainActor struct PreviewTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_DEMO_PREVIEWS"] == "1"))
    func renderSandbox() async throws {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(".build")
        let model = Console()
        func render(_ label: String, width: Int = 1020, height: Int = 724, dark: Bool = false) throws {
            let size = CGSize(width: width, height: height)
            let host = NSHostingView(
                rootView:
                    Workspace(model: model).frame(width: size.width, height: size.height)
                    .environment(\.colorScheme, dark ? .dark : .light))
            host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.frame = CGRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            bitmap.size = size
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let bytes = try #require(bitmap.representation(using: .png, properties: [:]))
            try bytes.write(to: folder.appendingPathComponent(label + ".png"))
            #expect(bytes.count > 10000)
            #expect(host.bounds.size == size)
        }
        try render("sandbox")
        try render("compact", width: 760, height: 540, dark: true)
        model.start()
        let session = try #require(model.session)
        for _ in 0..<3 { await session.approve(session.ticket)?.value }
        try render("review", dark: true)
        try render("review-small", width: 760, height: 540)
        model.expire(at: session.lastInteraction.advanced(by: .seconds(90)))
        #expect(session.warningActive && session.countdown == "0:30")
        try render("warning", width: 760, height: 540, dark: true)
        session.pause()
        try render("paused", width: 1280, height: 800)
        session.resume()
        for _ in 0..<5 { await session.approve(session.ticket)?.value }
        #expect(session.phase == .done)
        try render("finished")
        model.reset()
        model.start()
        let expiring = try #require(model.session)
        for _ in 0..<2 { await expiring.approve(expiring.ticket)?.value }
        model.expire(at: expiring.lastInteraction.advanced(by: .seconds(120)))
        #expect(expiring.stopReason == .timeout && expiring.preview == nil)
        try render("timeout", width: 760, height: 540)
        model.reset()
        model.live = true
        try render("setup", width: 760, height: 540)
        model.provider = .api
        model.prompt = String(repeating: "Synthetic task. ", count: 150)
        try render("api-setup", dark: true)
    }
}
