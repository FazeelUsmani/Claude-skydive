import SwiftUI

extension Session {
    var status: String {
        if paused { return "Paused" }
        switch phase {
        case .send: return "Ready to send"
        case .review: return "Review needed"
        case .working: return action == nil ? "Waiting for reply" : "Performing step"
        case .done: return "Finished"
        case .stopped: return stopReason?.label ?? "Stopped"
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
        .accessibilityIdentifier("run.pause")
        .help(session.paused ? "Resume and review again" : "Pause and discard the current approval")
        // A destructive SwiftUI button rejects the first click in a background window.
        // Stop cancels pending work and must be reachable without first activating the app.
        Button {
            session.stop()
        } label: {
            Label("Stop", systemImage: "stop.fill").foregroundStyle(.red)
        }
        .accessibilityIdentifier("run.stop")
        .help("End the task and discard pending steps")
    }
}

@MainActor final class StatusPanel {
    private var panel: NSPanel?

    func show(_ session: Session, context: String = "Sandbox") {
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
        p.contentView = NSHostingView(rootView: OverlayControls(session: session, context: context))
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
    let context: String
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        HStack(spacing: 12) {
            Button {
                NSApp.activate()
                NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) })?.makeKeyAndOrderFront(nil)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "cursorarrow.rays").foregroundStyle(Color.flight)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(verbatim: context).lineLimit(1).foregroundStyle(.secondary)
                            if session.warningActive {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                            Text(session.countdown).monospacedDigit().fixedSize()
                        }.font(.caption)
                        Text(session.status).font(.headline).lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
            }.buttonStyle(.plain).help("Return to Claude Computer Use")
                .accessibilityLabel("Return to Claude Computer Use, " + context + ", " + session.status)
                .accessibilityValue(session.remainingDescription)
            Spacer(minLength: 0)
            RunControls(session: session).fixedSize()
        }
        .padding(.horizontal, 14).frame(width: 384, height: 52)
        .background(
            solid ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.14)).allowsHitTesting(false))
    }
}
