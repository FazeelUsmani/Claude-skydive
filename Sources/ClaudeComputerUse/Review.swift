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
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: session.active ? "hand.raised.fill" : "flag.checkered")
                    .font(.title3.bold())
                Spacer()
                if session.phase == .working { ProgressView().controlSize(.small) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    if live && session.active {
                        Text(verbatim: target).font(.headline).textSelection(.enabled)
                    }
                    if session.active && session.turns == 0 {
                        Text(verbatim: task).textSelection(.enabled)
                    }
                    if case .type(let text) = session.action {
                        Text(verbatim: "“\(text)”").font(.body.monospaced()).textSelection(.enabled)
                    }
                    if !session.answer.isEmpty {
                        Text(live ? "Claude" : "Simulator").font(.caption.bold()).foregroundStyle(.secondary)
                        Text(verbatim: session.answer).textSelection(.enabled)
                    }
                    if let error = session.error { Text(error).foregroundStyle(.red) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(id)
            }.frame(height: session.active ? 86 : 146)
            if session.active {
                Text(disclosure).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if session.paused {
                        Text("Resume to review this step.").font(.headline)
                    } else if session.phase != .working {
                        if live {
                            Toggle(
                                "I reviewed this step",
                                isOn: Binding(
                                    get: { confirmed == id },
                                    set: { confirmed = $0 ? id : nil }))
                        }
                        Spacer()
                        Button(approval) { session.approve(id) }
                            .buttonStyle(.borderedProminent).tint(.teal).controlSize(.large)
                            .focusable(false)
                            .disabled(live && (confirmed != id || !previewValid))
                    }
                }.frame(height: 36)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var previewValid: Bool {
        guard let data = session.image else { return session.screenshots == 0 }
        return NSImage(data: data)?.isValid == true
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

    private var disclosure: String {
        if !live { return "Simulated only. No network or desktop input." }
        if session.paused { return "A request already sent may finish and incur charges." }
        if session.action == .screenshot {
            return "Capture the entire selected window, including covered content. Inspect it before sending."
        }
        if session.action != nil {
            return
                "This will focus the target and perform real input. The image may be stale. Check the actual window and stop if the action is unsafe."
        }
        if provider == .subscription {
            return
                "Claude Code sends the task, approved steps and all \(session.screenshots) images to Anthropic. Plan limits and extra usage charges may apply."
        }
        return
            "Paid API request. Sends your task, conversation, tool results and captured images (\(session.screenshots) total) to Anthropic. Stop if any contain private data."
    }
}
