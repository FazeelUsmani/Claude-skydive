import SwiftUI

struct Review: View {
    let session: Session
    let live: Bool
    let provider: Provider
    let target: String
    let task: String
    @ViewState private var confirmed: UUID?

    var body: some View {
        let id = session.ticket
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Image(
                    systemName: session.active
                        ? "hand.raised.fill" : (session.phase == .done ? "checkmark.circle.fill" : "stop.circle")
                )
                .foregroundStyle(Color.flight).accessibilityHidden(true)
                Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("review.title")
                Spacer()
                if session.phase == .working {
                    ProgressView().controlSize(.small).accessibilityLabel("Step in progress")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if session.stopReason == .timeout {
                        Text("The two-minute timer expired. Pending approvals and the preview were cleared. Start a new task to continue.")
                            .accessibilityIdentifier("review.timeout")
                    }
                    if live && session.active {
                        Text(verbatim: target).font(.callout.weight(.semibold)).textSelection(.enabled)
                    }
                    if session.active && session.turns == 0 {
                        Text(verbatim: task).textSelection(.enabled)
                    }
                    if case .type(let text) = session.action {
                        Text(verbatim: "“\(text)”").font(.body.monospaced().bold()).textSelection(.enabled)
                            .accessibilityIdentifier("review.text")
                    }
                    if !session.answer.isEmpty {
                        Text(verbatim: (live ? "Claude  ·  " : "Simulator  ·  ") + session.answer)
                            .textSelection(.enabled)
                    }
                    if let error = session.error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                            .accessibilityIdentifier("review.error")
                    }
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }.id(id)
            if session.active {
                Divider()
                Text(disclosure).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("review.privacy")
                if session.paused {
                    Text("Resume to review this step.").font(.headline).frame(height: 34)
                } else if session.phase != .working {
                    HStack {
                        if live {
                            Toggle(
                                "I reviewed this step",
                                isOn: Binding(
                                    get: { confirmed == id }, set: { confirmed = $0 ? id : nil })
                            )
                            .toggleStyle(.checkbox).accessibilityIdentifier("review.confirm")
                        }
                        Spacer()
                        Button(approval) { session.approve(id) }
                            .buttonStyle(.borderedProminent).tint(.actionFill).controlSize(.large)
                            .accessibilityIdentifier("review.approve")
                            .disabled(live && (confirmed != id || !previewValid))
                    }.frame(minHeight: 34)
                }
            }
        }
        .padding(15).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.1)))
    }

    private var previewValid: Bool {
        session.image == nil ? session.screenshots == 0 : session.preview?.isValid == true
    }

    private var title: String {
        if session.paused { return "Task paused" }
        if session.phase == .working { return session.action?.label ?? "Sending request" }
        if let action = session.action { return action.label }
        if session.phase == .send {
            if !live { return "Continue simulation" }
            return session.turns == 0 ? "Send task to Claude" : "Send results to Claude"
        }
        return session.status
    }

    private var approval: String {
        if session.phase == .send { return live ? "Send to Anthropic" : "Simulate reply" }
        if !live { return "Simulate step" }
        return session.action == .screenshot ? "Capture locally" : "Allow input once"
    }

    private var imageCount: String {
        switch session.screenshots {
        case 0: "no images"
        case 1: "one image"
        default: "all \(session.screenshots) images"
        }
    }

    private var disclosure: String {
        if !live { return "Simulated only. No network or desktop input." }
        if session.paused { return "Paused. A request already sent may finish and incur charges." }
        if session.action == .screenshot {
            return "Capture the entire selected window, including covered content. Inspect it before sending."
        }
        if session.action != nil {
            return
                "Real input will focus the target. Verify the current window and exact action. The preview may be stale."
        }
        if provider == .subscription {
            return
                "Claude Code sends the task, approved steps and \(imageCount) to Anthropic. Plan limits and extra charges may apply."
        }
        return
            "Paid API request. Sends your task, history, results and \(imageCount) to Anthropic. Check for private data."
    }
}
