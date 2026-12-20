import SwiftUI

extension Session {
    var status: String {
        if paused { return "Paused" }
        switch phase {
        case .send: return "Ready to send"
        case .review: return "Review needed"
        case .working: return action == nil ? "Waiting for reply" : "Performing step"
        case .done: return "Finished"
        case .stopped: return "Stopped"
        case .failed: return "Blocked"
        }
    }
}

struct RunControls: View {
    let session: Session

    var body: some View {
        Button {
            if session.paused { session.resume() } else { session.pause() }
        } label: {
            Label(session.paused ? "Resume" : "Pause", systemImage: session.paused ? "play.fill" : "pause.fill")
        }
        // A destructive SwiftUI button rejects the first click in a background window.
        // Stop cancels pending work and must be reachable without first activating the app.
        Button {
            session.stop()
        } label: {
            Label("Stop", systemImage: "stop.fill").foregroundStyle(.red)
        }
    }
}

@MainActor final class StatusPanel {
    private var panel: NSPanel?

    func show(_ session: Session) {
        hide()
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 384, height: 52),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = NSHostingView(rootView: OverlayControls(session: session))
        if let frame = NSScreen.main?.visibleFrame {
            p.setFrameTopLeftPoint(NSPoint(x: frame.maxX - 400, y: frame.maxY - 16))
        }
        p.orderFrontRegardless()
        panel = p
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct OverlayControls: View {
    let session: Session

    var body: some View {
        HStack(spacing: 12) {
            Button {
                NSApp.activate()
                NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) })?.makeKeyAndOrderFront(nil)
            } label: {
                Label(session.status, systemImage: "paperplane.fill").font(.headline)
            }.buttonStyle(.plain).help("Return to Claude Computer Use")
            Spacer()
            RunControls(session: session)
        }
        .padding(.horizontal, 14).frame(width: 384, height: 52)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
