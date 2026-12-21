import SwiftUI

/// Display the scope outside the setup sheet so a system prompt never competes
/// with the sheet and the selected window stays visible.
struct TargetConsentView: View {
    let model: Console
    let target: Target

    var body: some View {
        let id = model.controlID
        let name = target.app.localizedName ?? target.bundleID
        let waiting = model.consent == .awaiting
        let message = model.notice.isEmpty ? model.consent.message : model.notice
        VStack(spacing: 10) {
            Label("Control access", systemImage: "hand.raised").font(.headline)
            Text(verbatim: name).font(.title3.bold()).lineLimit(1).truncationMode(.middle)
            Text(verbatim: target.bundleID).font(.callout.monospaced()).textSelection(.enabled)
                .lineLimit(2).truncationMode(.middle).help(target.bundleID)
            if !model.scopedRequestsAvailable {
                Text("Per-app requests unavailable. Use Sandbox for a permission-free task.").font(.callout)
            }
            Text(verbatim: message)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Control of \(name). \(message)")
                .accessibilityIdentifier("control.status")
                .onChange(of: message) { _, text in AccessibilityNotification.Announcement(text).post() }
            HStack(spacing: 10) {
                if waiting {
                    ReviewActionButton(
                        title: "Cancel wait", identifier: "control.cancel",
                        help: "Stop waiting here. A macOS prompt may still need dismissal."
                    ) { model.cancelControl(id) }
                    ReviewActionButton(
                        title: "Check decision", identifier: "control.decision",
                        help: "End this wait and check permission without activating the app."
                    ) { model.checkDecision(id) }
                } else {
                    if model.scopedRequestsAvailable && model.consent != .verified && model.consent != .needsFocus {
                        ReviewActionButton(
                            title: name.count <= 19 ? "Request access to \(name)" : "Request access",
                            identifier: "control.request",
                            help: "Ask macOS about control of \(target.bundleID) only. No action will run.",
                            label: "Request access to \(name)"
                        ) { model.requestControl(id) }
                        .disabled(!model.canRequestControl)
                    }
                    ReviewActionButton(
                        title: "Check focus", identifier: "control.focus",
                        help: "Activate \(name) and verify the selected window without taking an image or sending input."
                    ) { Task { await model.checkTarget(for: id) } }
                    .disabled(!model.canCheckFocus)
                }
            }.fixedSize().id(id)
            if waiting {
                Text("60-second limit · No automatic focus, capture or input.").font(.callout)
            } else if model.scopedRequestsAvailable {
                Text("Permission applies to this app. Each action still requires review.").font(.callout)
            }
        }
        .multilineTextAlignment(.center).padding(12)
    }
}
