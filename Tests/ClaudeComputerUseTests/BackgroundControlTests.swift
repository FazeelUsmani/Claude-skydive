import SwiftUI
import Testing

@testable import ClaudeComputerUse

@MainActor private final class WaitingPeer: Driver {
    let screen = Screen(frame: CGRect(x: 0, y: 0, width: 800, height: 480))
    var started = false
    func call(_ request: URLRequest) async throws -> Data {
        started = true
        try await Task.sleep(for: .seconds(15))
        throw Failure.transport
    }
    func perform(_ action: Action) async throws -> Data? { throw Failure.input }
}

// Opt in on a logged-in Mac. Synthetic events stay inside the test process.
@MainActor
@Suite(
    .serialized,
    .enabled(
        if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_CONTROL_TESTS"] == "1"
            || ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_STOP_TESTS"] == "1"))
struct BackgroundControlTests {
    enum Surface: CaseIterable { case main, overlay }

    enum Control: CaseIterable {
        case stop, stopPaused, pause, resume, pauseBusy, resumeBusy, stopBusy
        var busy: Bool { self == .pauseBusy || self == .resumeBusy || self == .stopBusy }
        var startsPaused: Bool { self == .stopPaused || self == .resume || self == .resumeBusy }
        var stops: Bool { self == .stop || self == .stopPaused || self == .stopBusy }
    }

    @Test(arguments: Surface.allCases, Control.allCases)
    func firstClickInBackground(surface: Surface, control: Control) async throws {
        _ = NSApplication.shared
        let model = Console(openDemo: !control.busy)
        let peer = WaitingPeer()
        let session: Session
        if control.busy {
            session = Session(task: "Wait for simulated reply", driver: peer)
            session.approve(session.ticket)
            for _ in 0..<100 where !peer.started { await Task.yield() }
            try #require(peer.started)
        } else {
            session = try #require(model.session)
            for _ in 0..<3 { await session.approve(session.ticket)?.value }
            try #require(session.action == .click(Pixel(x: 155, y: 225), count: 1))
            try #require(session.image != nil)
        }
        defer { if session.active { session.stop() } }
        if control.startsPaused { session.pause() }
        let pending = session.ticket
        let priorEvents = session.events.count
        let image = session.image

        let overlay = StatusPanel()
        let window: NSWindow
        // Center of each trailing control in each fixed-size layout, in host coordinates.
        let point: CGPoint
        switch surface {
        case .main:
            window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 960, height: 660),
                styleMask: [.titled], backing: .buffered, defer: false)
            if control.busy {
                window.contentView = NSHostingView(
                    rootView: VStack {
                        HStack {
                            Spacer()
                            RunControls(session: session)
                        }.frame(height: 30)
                        Spacer()
                    }.padding(24).frame(width: 960, height: 660))
            } else {
                window.contentView = NSHostingView(
                    rootView: Workspace(model: model).frame(width: 960, height: 660))
            }
            window.orderFrontRegardless()
            point = CGPoint(x: control.stops ? 900 : 810, y: 39)
        case .overlay:
            let existing = NSApp.windows
            overlay.show(session)
            window = try #require(
                NSApp.windows.first {
                    $0 is NSPanel && $0.styleMask.contains(.nonactivatingPanel) && !existing.contains($0)
                })
            point = CGPoint(x: control.stops ? 334 : 244, y: 26)
        }
        defer {
            overlay.hide()
            window.orderOut(nil)
        }
        try await Task.sleep(for: .milliseconds(200))
        let host = try #require(window.contentView)
        host.layoutSubtreeIfNeeded()
        try #require(window.isVisible && !window.isKeyWindow && !NSApp.isActive)
        let position = host.convert(point, to: nil)
        func mouse(_ kind: NSEvent.EventType) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: kind, location: position, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                    pressure: kind == .leftMouseDown ? 1 : 0))
        }
        let down = try mouse(.leftMouseDown)
        let hit = try #require(host.hitTest(host.convert(point, to: host.superview)))
        // A nonactivating panel can deliver the event even when the view rejects first mouse.
        // Check both AppKit's decision and the effect of exactly one down/up pair.
        #expect(hit.acceptsFirstMouse(for: down))
        window.sendEvent(down)
        window.sendEvent(try mouse(.leftMouseUp))
        try await Task.sleep(for: .milliseconds(100))
        #expect(session.ticket != pending)
        #expect(session.approve(pending) == nil)
        #expect(session.turns == (control.busy ? 1 : 2))
        #expect(session.events.count == priorEvents + 1)
        if control.stops {
            try #require(session.phase == .stopped)
            #expect(!session.active && !session.paused)
            #expect(session.action == nil && session.image == nil)
            #expect(session.events.last == "Stopped")
        } else if control.busy {
            #expect(session.phase == .working && session.active)
            #expect(session.paused == (control == .pauseBusy))
            #expect(session.approve(session.ticket) == nil)
        } else {
            #expect(session.phase == .review && session.active)
            #expect(session.paused == (control == .pause))
            #expect(session.image == image)
            #expect(session.action == .click(Pixel(x: 155, y: 225), count: 1))
            if session.paused { #expect(session.approve(session.ticket) == nil) }
        }
        if surface == .overlay { #expect(!NSApp.isActive && !window.isKeyWindow) }
    }
}
