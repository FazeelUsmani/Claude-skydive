import SwiftUI
import Testing

@testable import ClaudeComputerUse

// Offscreen test surfaces, generated content only. No display or external windows are captured.
@MainActor struct PreviewTests {
    // Omit AppKit's EXIF and resolution tags. Copy complete chunks so the
    // compressed pixels and their checksums remain exactly as encoded.
    private func previewPNG(_ bitmap: NSBitmapImageRep) throws -> Data {
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        var result = data.prefix(8)
        var offset = 8
        while offset < data.count {
            try #require(offset + 12 <= data.count)
            let length = data.withUnsafeBytes {
                Int(UInt32(bigEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            }
            let end = offset + 12 + length
            try #require(end <= data.count)
            let kind = String(decoding: data[(offset + 4)..<(offset + 8)], as: UTF8.self)
            if kind != "eXIf" && kind != "pHYs" {
                result.append(data[offset..<end])
            }
            offset = end
        }
        return result
    }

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
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .environment(\.appearsActive, true)
                    .environment(\.displayScale, 2))
            // A never-shown window gives SwiftUI the display backing scale for text.
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            defer { window.contentView = nil }
            host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.frame = CGRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            // Keep the point layout of the app and draw the controls at Retina resolution.
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width * 2, pixelsHigh: height * 2,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            bitmap.size = size
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let bytes = try previewPNG(bitmap)
            let decoded = try #require(NSBitmapImageRep(data: bytes))
            try #require(decoded.pixelsWide == width * 2 && decoded.pixelsHigh == height * 2)
            try bytes.write(to: folder.appendingPathComponent(label + ".png"), options: .atomic)
            #expect(bytes.count > 10000)
            #expect(host.bounds.size == size)
        }
        try render("sandbox")
        try render("compact", width: 760, height: 540, dark: true)
        model.start()
        let session = try #require(model.session)
        try #require(!model.live && session.phase == .send && session.turns == 0)
        try render("launch")
        for _ in 0..<3 { await session.approve(session.ticket)?.value }
        try #require(session.action == .click(Pixel(x: 155, y: 225), count: 1))
        try render("review", dark: true)
        try render("review-small", width: 760, height: 540)
        model.expire(at: session.lastInteraction.advanced(by: .seconds(90)))
        try #require(session.warningActive && session.countdown == "0:30")
        try render("warning", width: 760, height: 540, dark: true)
        session.pause()
        try render("paused", width: 1280, height: 800)
        session.resume()
        for _ in 0..<5 { await session.approve(session.ticket)?.value }
        try #require(session.phase == .done && session.turns == 3 && session.screenshots == 2)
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
