import SwiftUI

struct Sidebar: View {
    @Bindable var model: Console
    @Binding var setup: Bool
    let compact: Bool

    static func requestSummary(_ turns: Int, live: Bool) -> String {
        if live { return "\(turns) of 10 requests" }
        return turns == 1 ? "1 simulated request" : "\(turns) simulated requests"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 20) {
            HStack(spacing: 11) {
                Image(systemName: "cursorarrow.rays")
                    .font(.system(size: 21, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        LinearGradient(
                            colors: [.actionFill, Color(red: 0.48, green: 0.33, blue: 0.87)],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                    .accessibilityHidden(true)
                Text("Claude Computer Use").font(.system(.headline, design: .rounded).weight(.bold))
                    .lineLimit(2).accessibilityAddTraits(.isHeader)
            }
            if model.session == nil {
                Picker("Mode", selection: $model.live) {
                    Text("Sandbox").tag(false)
                    Text("Live • Claude").tag(true)
                }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
                    .disabled(model.loading || model.voice.listening).accessibilityIdentifier("task.mode")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 10 : 18) {
                    if let s = model.session {
                        caption("Task")
                        Text(verbatim: model.task).font(.body.weight(.medium)).lineSpacing(2)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        Divider()
                        activity(s)
                    } else if model.live {
                        editor
                    } else {
                        caption("Demo task")
                        Text(verbatim: model.task).font(.title3.weight(.semibold)).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                        Divider()
                        caption("How it works")
                        tip("viewfinder", "Preview", "Inspect the selected window.")
                        tip("hand.raised", "Decide", "Approve one step at a time.")
                        tip("checkmark.circle", "Verify", "Review the updated list.")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(3)
            }
            Divider()
            if let s = model.session {
                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        Self.requestSummary(s.turns, live: model.live),
                        systemImage: "arrow.left.arrow.right"
                    ).font(.callout.weight(.semibold))
                    if model.live {
                        Text(
                            "\(s.screenshots) captured • \(model.provider == .api ? "\(s.tokens) tokens" : "Claude Code")"
                        )
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            } else {
                Button {
                    setup = true
                } label: {
                    Label("Permissions & setup", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity)
                }
                .controlSize(.large).disabled(model.voice.listening || model.loading)
                .accessibilityIdentifier("task.setup")
            }
        }
        .padding(compact ? 14 : 19)
    }

    private func caption(_ text: String) -> some View {
        Text(text.uppercased()).font(.caption.weight(.bold)).tracking(1.1)
            .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
    }

    private func tip(_ icon: String, _ title: String, _ explanation: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon).foregroundStyle(Color.flight).frame(width: 28, height: 28)
                .background(Color.flight.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(explanation).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            caption("Connection")
            Picker("Account", selection: $model.provider) {
                ForEach(Provider.allCases) { Text($0.rawValue).tag($0) }
            }.labelsHidden().disabled(model.loading || model.voice.listening)
            readiness("Screen Recording", model.access.recording)
            readiness(Access.controlName, model.access.input, positive: "Check app")
            if model.provider == .api {
                readiness("API key", model.access.key)
            } else {
                readiness("Claude Code", model.access.cli, positive: "Installed")
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: 8) {
            caption("Your task")
            TextField("What should Claude do?", text: $model.prompt, axis: .vertical)
                .lineLimit(3...6).textFieldStyle(.roundedBorder).disabled(model.voice.listening)
                .accessibilityIdentifier("task.draft")
            HStack {
                Button {
                    if model.voice.listening {
                        model.voice.stop()
                    } else if !model.access.voiceReady {
                        setup = true
                    } else {
                        let prior = model.prompt.isEmpty ? "" : model.prompt + " "
                        model.voice.start { [weak console = model] text in console?.prompt = prior + text }
                    }
                } label: {
                    Label(
                        model.voice.listening ? "End dictation" : "Dictate",
                        systemImage: model.voice.listening ? "stop.circle.fill" : "mic")
                }.disabled(model.loading)
                Spacer()
                Text("\(model.task.utf8.count) / 2000 B")
                    .font(.caption.monospacedDigit()).foregroundStyle(
                        model.task.utf8.count > 2000 ? Color.red : .secondary)
            }
            if model.task.utf8.count > 2000 { Text("Shorten your task to 2,000 bytes.").foregroundStyle(.red) }
            if !model.voice.message.isEmpty { Text(model.voice.message).font(.callout) }
        }
        VStack(alignment: .leading, spacing: 8) {
            caption("Target window")
            HStack {
                Picker("Choose window", selection: $model.selection) {
                    Text("Choose window").tag(nil as CGWindowID?)
                    ForEach(model.windows) { w in Text(verbatim: w.label).tag(Optional(w.id)) }
                }.labelsHidden().frame(maxWidth: .infinity).disabled(model.loading || !model.access.recording)
                Button {
                    Task { await model.listWindows() }
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 22, height: 20)
                }.disabled(!model.access.recording || model.loading || model.voice.listening)
                    .help("List open windows").accessibilityLabel("Refresh window list")
            }
            if let selected = model.selected {
                let id = model.controlID
                PointCheck(screen: Screen(frame: selected.frame)) { point in
                    Task { await model.checkTarget(pointer: point, for: id) }
                }
                .id(selected.id)
                .disabled(!model.canCheckPoint)
            } else {
                Text(
                    model.access.recording
                        ? "Refresh to list open windows." : "Enable Screen Recording to list windows."
                )
                .foregroundStyle(.secondary).font(.callout)
            }
            if model.selected == nil && !model.notice.isEmpty {
                Text(model.notice).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func readiness(_ label: String, _ ready: Bool, positive: String = "Ready") -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(ready ? Color.flight : .primary).accessibilityHidden(true)
            Text(label).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 3)
            Text(ready ? positive : "Required").font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
    }

    private func activity(_ s: Session) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            caption("Activity")
            if s.events.isEmpty { Text("Waiting for your review").foregroundStyle(.secondary) }
            ForEach(s.events.indices.reversed(), id: \.self) { index in
                let latest = index == s.events.count - 1
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(String(format: "%02d", index + 1)).font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(latest ? Color.flight : .secondary).frame(width: 24)
                    Text(s.events[index]).font(.callout.weight(latest ? .semibold : .regular))
                        .foregroundStyle(latest ? .primary : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }.accessibilityElement(children: .combine)
            }
        }
    }
}

private struct PointCheck: View {
    let screen: Screen
    let check: (Pixel) -> Void
    @ViewState private var x = ""
    @ViewState private var y = ""

    var body: some View {
        let point = screen.checkedPixel(x: x, y: y)
        DisclosureGroup("Check pointer location") {
            VStack(alignment: .leading, spacing: 6) {
                Text("Image pixels from the top left. X 0–\(screen.width - 1), Y 0–\(screen.height - 1).")
                HStack {
                    TextField("X", text: $x).accessibilityLabel("Horizontal image pixel")
                    TextField("Y", text: $y).accessibilityLabel("Vertical image pixel")
                    Button("Check point") {
                        if let point { check(point) }
                    }
                    .disabled(point == nil)
                    .accessibilityIdentifier("target.checkPoint")
                }
                Text("Activates the window. No capture, upload or click.")
            }
            .font(.callout).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
    }
}
