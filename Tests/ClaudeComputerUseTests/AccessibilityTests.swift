import SwiftUI
import Testing

@testable import ClaudeComputerUse

// A display with less usable space otherwise silently shortens the requested test
// sizes. Allow the synthetic surface to extend offscreen on small Macs.
private final class LayoutTestWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

// Exercise the same native controls as keyboard and assistive-technology users.
// The active window's accessibility tree is independently inspected outside the test host.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_CONTROL_TESTS"] == "1"))
struct AccessibilityTests {
    private func extensionButton(in view: NSView, id: String = "review.continue") -> NSButton? {
        if let button = view as? NSButton, button.accessibilityIdentifier() == id {
            return button
        }
        for child in view.subviews {
            if let button = extensionButton(in: child, id: id) { return button }
        }
        return nil
    }

    @Test func scopedConsentActionsAndStatusAtMinimumSize() async throws {
        _ = NSApplication.shared
        let fake = ConsentFixture()
        let model = await fake.console()
        let host = NSHostingView(rootView: Workspace(model: model))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: WorkspaceLayout.minimum),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        func button(_ id: String) async throws -> NSButton {
            try await Task.sleep(for: .milliseconds(160))
            host.layoutSubtreeIfNeeded()
            let b = try #require(extensionButton(in: host, id: id))
            #expect(b.isAccessibilityElement() && b.accessibilityRole() == .button)
            #expect(b.isEnabled && !b.isHiddenOrHasHiddenAncestor)
            #expect(host.bounds.contains(b.convert(b.bounds, to: host)))
            return b
        }
        let request = try await button("control.request")
        #expect(request.accessibilityLabel()?.contains("Sample Editor") == true)
        #expect(request.accessibilityHelp()?.contains("example.Editor") == true)
        try #require(request.accessibilityPerformPress())
        let cancel = try await button("control.cancel")
        #expect(model.consent.message.contains("Awaiting permission"))
        #expect(cancel.accessibilityLabel() == "Cancel wait")
        #expect(extensionButton(in: host, id: "control.focus") == nil)
        try #require(cancel.accessibilityPerformPress())
        #expect(model.consent == .cancelled)
        let retry = try await button("control.request")
        try #require(retry.accessibilityPerformPress())
        let decision = try await button("control.decision")
        #expect(decision.accessibilityLabel() == "Check decision")
        fake.permitted = true
        try #require(decision.accessibilityPerformPress())
        let focus = try await button("control.focus")
        #expect(focus.accessibilityLabel() == "Check focus")
        #expect(model.consent == .needsFocus && !model.canStart && fake.checks == 0)
        try #require(focus.accessibilityPerformPress())
        try await Task.sleep(for: .milliseconds(120))
        #expect(model.consent == .verified && fake.checks == 1 && model.session == nil)
        #expect(fake.prompts == ["example.Editor", "example.Editor"])
    }

    @Test func continueReviewingHasAnAccessibleActionAtMinimumSize() async throws {
        _ = NSApplication.shared
        let model = Console(openDemo: true)
        let session = try #require(model.session)
        for _ in 0..<2 { await session.approve(session.ticket)?.value }
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: WorkspaceLayout.minimum),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: Workspace(model: model))
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(180))
        host.layoutSubtreeIfNeeded()
        let button = try #require(extensionButton(in: host))
        #expect(button.isAccessibilityElement())
        #expect(button.accessibilityRole() == .button)
        #expect(button.accessibilityLabel() == "Continue reviewing")
        #expect(button.accessibilityHelp()?.contains("approval") == true)
        #expect(button.isEnabled && !button.isHiddenOrHasHiddenAncestor)
        #expect(host.bounds.contains(button.convert(button.bounds, to: host)))
        let ticket = session.ticket
        let original = try #require(session.image)
        session.updateCountdown(at: session.lastInteraction.advanced(by: .seconds(95)))
        #expect(session.warningActive)
        try #require(button.accessibilityPerformPress())
        try await Task.sleep(for: .milliseconds(180))
        #expect(session.ticket != ticket && session.approve(ticket) == nil)
        #expect(session.phase == .send && session.turns == 1 && session.screenshots == 1)
        #expect(session.image == original && !session.warningActive && session.secondsRemaining == 120)
        session.pause()
        try await Task.sleep(for: .milliseconds(120))
        #expect(extensionButton(in: host) == nil)
    }

    func click(_ window: NSWindow, _ point: CGPoint) async throws {
        let host = try #require(window.contentView)
        host.layoutSubtreeIfNeeded()
        let local = host.convert(point, to: nil)
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: kind, location: local, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: kind == .leftMouseDown ? 1 : 0))
            window.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(85))
    }

    @Test func firstRunChecklistAtMinimumSize() async throws {
        _ = NSApplication.shared
        let model = Console(openDemo: true)
        let session = try #require(model.session)
        let size = WorkspaceLayout.minimum
        let window = LayoutTestWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: Workspace(model: model))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(180))

        // Exercise the visible buttons in the compact layout. Events stay inside this window.
        let approval = CGPoint(x: size.width - 85, y: size.height - 48)
        let pause = CGPoint(x: size.width - 135, y: 36)
        let trailing = CGPoint(x: size.width - 55, y: 36)
        try #require(!model.live && session.phase == .send && session.turns == 0)
        try await click(window, approval)
        try #require(session.action == .screenshot && session.image == nil)
        try await click(window, approval)
        try #require(session.phase == .send && session.screenshots == 1)
        try await click(window, approval)
        let pending = Action.click(Pixel(x: 155, y: 225), count: 1)
        try #require(session.action == pending)
        try await click(window, pause)
        try #require(session.paused)
        try await click(window, approval)
        try await click(window, pause)
        try #require(!session.paused && session.action == pending && session.turns == 2)
        for _ in 0..<5 { try await click(window, approval) }
        try #require(session.phase == .done && session.turns == 3 && session.screenshots == 2)
        #expect(session.answer.contains("Pack for the coast"))

        try await click(window, trailing) // New task
        try #require(model.session == nil && !model.live)
        try await click(window, CGPoint(x: size.width - 85, y: size.height - 30)) // Start demo
        let next = try #require(model.session)
        try #require(next !== session && next.turns == 0)
        try await click(window, approval)
        try await click(window, approval)
        try #require(next.preview != nil)
        try await click(window, trailing) // Stop
        #expect(next.stopReason == .manual && next.preview == nil && next.image == nil)
    }

    @Test func resizeDuringReviewPreservesPauseResumeStop() async throws {
        _ = NSApplication.shared
        let console = Console(openDemo: true)
        let session = try #require(console.session)
        let window = LayoutTestWindow(
            contentRect: CGRect(x: 0, y: 0, width: 960, height: 660),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        if let display = NSScreen.screens.first(where: {
            $0.visibleFrame.width >= 1280 && $0.visibleFrame.height >= 850
        }) {
            window.setFrameTopLeftPoint(CGPoint(x: display.visibleFrame.minX, y: display.visibleFrame.maxY))
        }
        let host = NSHostingView(rootView: Workspace(model: console))
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        for size in [WorkspaceLayout.minimum, CGSize(width: 960, height: 660), CGSize(width: 1280, height: 800)] {
            window.setContentSize(size)
            try await Task.sleep(for: .milliseconds(150))
            host.layoutSubtreeIfNeeded()
            #expect(host.bounds.size == size)
            let inset = WorkspaceLayout(size: size).inset
            let toggle = CGPoint(x: size.width - inset - 119, y: inset + 20)
            try await click(window, toggle)
            try #require(session.paused)
            try await click(window, toggle)
            #expect(!session.paused && session.turns == 0)
        }
        try await click(window, CGPoint(x: 1220, y: 44))
        #expect(session.phase == .stopped)
    }

    @Test func liveReviewRequiresFreshConfirmationEvenAfterImmediateResume() async throws {
        _ = NSApplication.shared
        // Real review UI backed only by the scripted simulator.
        let s = Session(task: "Offline sample", driver: Sandbox())
        let review = Review(
            session: s, live: true, provider: .subscription, target: "Sample only", task: "Offline sample")
        let host = NSHostingView(rootView: VStack(spacing: 0) {
            ReviewCountdown(session: s)
            review.frame(width: 470, height: 212)
        }.frame(width: 470, height: 248))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 470, height: 248),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(180))
        let approve = CGPoint(x: 389, y: 216)
        let check = CGPoint(x: 24, y: 216)
        try await click(window, approve)
        #expect(s.phase == .send && s.turns == 0)
        try await click(window, check)
        s.pause()
        s.resume()
        try await click(window, approve)
        #expect(s.phase == .send && s.turns == 0)
        try await click(window, check)
        try await click(window, approve)
        try #require(s.phase == .review && s.turns == 1)
        try await click(window, approve)
        #expect(s.screenshots == 0)
        try await click(window, check)
        try await click(window, approve)
        try #require(s.phase == .send && s.screenshots == 1 && s.preview != nil)
        try await click(window, check)
        let ticket = s.ticket
        let button = try #require(extensionButton(in: host))
        let center = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: host)
        try await click(window, center)
        try #require(s.ticket != ticket && s.turns == 1 && s.image != nil)
        try await click(window, approve)
        #expect(s.phase == .send && s.turns == 1)
        try await click(window, check)
        try await click(window, approve)
        #expect(s.phase == .review && s.turns == 2)
    }
}
