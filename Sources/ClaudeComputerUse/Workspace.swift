import SwiftUI

struct Workspace: View {
    @Bindable var model: Console
    @ViewState private var showingSetup = false
    @ViewState private var demo = try? Sandbox().frame()
    @ViewState private var enlarge = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 300).background(.bar)
            Divider()
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Circle().fill(model.live ? .orange : Color.teal).frame(width: 9, height: 9)
                    Text(model.session?.status ?? (model.live ? "Live setup" : "Ready to simulate"))
                        .font(.title3.weight(.semibold))
                    Spacer()
                    if let s = model.session, s.active { RunControls(session: s) }
                }.frame(height: 30)
                preview
                if let s = model.session {
                    Review(
                        session: s, live: model.live, provider: model.provider,
                        target: model.selected?.label ?? "Simulated checklist",
                        task: model.task)
                } else {
                    instructions
                }
            }.padding(24)
        }
        .sheet(isPresented: $showingSetup) { PermissionsView(model: model) }
        .sheet(isPresented: $enlarge) {
            VStack {
                if let image = previewImage {
                    ScrollView([.vertical, .horizontal]) { Image(nsImage: image) }
                }
                Button("Close preview") { enlarge = false }.keyboardShortcut(.cancelAction)
            }.padding().frame(width: 816, height: 550)
        }
        .onChange(of: model.session?.active) { _, active in if active != true { enlarge = false } }
        .onChange(of: model.live) { _, live in
            model.reset()
            if live { model.refreshAccess() } else { model.sessionKey = "" }
        }
        .onChange(of: model.provider) { _, provider in
            if provider == .subscription { model.sessionKey = "" }
            model.refreshAccess()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if model.live && model.session == nil { model.refreshAccess() }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "paperplane.fill").font(.title2).foregroundStyle(.white)
                    .frame(width: 36, height: 36).background(.teal, in: RoundedRectangle(cornerRadius: 10))
                Text("Claude Computer Use")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
            }
            Picker("Mode", selection: $model.live) {
                Text("Sandbox").tag(false)
                Text("Live • Claude").tag(true)
            }.labelsHidden().pickerStyle(.segmented).tint(.teal)
                .disabled(model.session != nil || model.loading || model.voice.listening)
            if model.live && model.session == nil {
                Picker("Account", selection: $model.provider) {
                    ForEach(Provider.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                Text(model.live ? "Your task" : "Demo task").font(.headline)
                if model.live && model.session == nil {
                    TextField("What should Claude do?", text: $model.prompt, axis: .vertical)
                        .lineLimit(3...5).textFieldStyle(.roundedBorder)
                        .disabled(model.voice.listening)
                    HStack {
                        Button {
                            if model.voice.listening {
                                model.voice.stop()
                            } else if !model.access.voiceReady {
                                showingSetup = true
                            } else {
                                let prior = model.prompt.isEmpty ? "" : model.prompt + " "
                                model.voice.start { [weak console = model] text in console?.prompt = prior + text }
                            }
                        } label: {
                            Label(
                                model.voice.listening ? "End dictation" : "Dictate",
                                systemImage: model.voice.listening ? "stop.circle.fill" : "mic")
                        }
                        Spacer()
                        Text("\(model.task.utf8.count) / 2000 B")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(model.task.utf8.count > 2000 ? Color.red : .secondary)
                    }
                    if !model.voice.message.isEmpty { Text(model.voice.message).font(.caption) }
                    Text("Target window").font(.headline).padding(.top, 6)
                    HStack {
                        Picker("Choose window", selection: $model.selection) {
                            Text("Choose window").tag(nil as CGWindowID?)
                            ForEach(model.windows) { w in Text(verbatim: w.label).tag(Optional(w.id)) }
                        }.labelsHidden().frame(maxWidth: .infinity)
                        Button {
                            Task { await model.listWindows() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }.disabled(!model.access.recording || model.loading).help("List open windows")
                    }
                    if !model.notice.isEmpty { Text(model.notice).font(.caption).foregroundStyle(.orange) }
                } else {
                    Text(verbatim: model.task).font(.body).lineSpacing(3).lineLimit(5)
                    if let target = model.selected {
                        Text(verbatim: target.label).font(.caption).lineLimit(2).foregroundStyle(.secondary)
                    }
                }
            }
            if let s = model.session {
                Divider()
                activity(s)
                if !s.active {
                    Button("New task") { model.reset() }.buttonStyle(.borderedProminent).tint(.teal).controlSize(
                        .large)
                }
            } else {
                Button {
                    model.start()
                } label: {
                    Label(model.live ? "Review live task" : "Start demo", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(.teal).controlSize(.large).disabled(!model.canStart)
                Spacer(minLength: 0)
                if model.live {
                    VStack(alignment: .leading, spacing: 9) {
                        readiness("Screen Recording", model.access.recording)
                        readiness("Accessibility", model.access.input)
                        if model.provider == .api {
                            readiness("API key", model.access.key)
                        } else {
                            readiness("Claude Code", model.access.cli, positive: "Installed")
                        }
                    }
                } else {
                    Label("Offline simulation", systemImage: "lock.shield").font(.headline)
                    Text(
                        "No network, permissions or API key needed. The demo uses a scripted task and a simulated window."
                    )
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                Button {
                    showingSetup = true
                } label: {
                    Label("Permissions & setup", systemImage: "slider.horizontal.3")
                }.disabled(model.voice.listening)
            }
        }.padding(21)
    }

    private func readiness(_ label: String, _ ready: Bool, positive: String = "Ready") -> some View {
        HStack {
            Image(systemName: ready ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ready ? Color.teal : .orange)
            Text(label)
            Spacer()
            Text(ready ? positive : "Required").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func activity(_ s: Session) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Activity").font(.headline)
            if s.events.isEmpty { Text("Waiting for your review").foregroundStyle(.secondary) }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(s.events.indices.reversed(), id: \.self) { i in
                        HStack(alignment: .firstTextBaseline) {
                            Text(String(format: "%02d", i + 1)).font(.caption.monospacedDigit()).foregroundStyle(
                                .secondary)
                            Text(s.events[i]).foregroundStyle(i == s.events.count - 1 ? .primary : .secondary)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(
                model.live
                    ? (model.provider == .api
                        ? "\(s.turns)/10 API requests  •  \(s.tokens) tokens"
                        : "\(s.turns)/10 Claude Code requests") : "\(s.turns) simulated requests"
            )
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private var previewImage: NSImage? {
        let data = model.session?.image ?? (model.live ? nil : demo)
        return data.flatMap { NSImage(data: $0) }
    }

    private var preview: some View {
        VStack(spacing: 0) {
            HStack {
                Label(model.live ? "Last local capture" : "Simulated window", systemImage: "macwindow")
                    .font(.headline)
                Spacer()
                if let s = model.session, s.image != nil {
                    Text("\(s.screen.width) × \(s.screen.height)").font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if previewImage != nil {
                    Button {
                        enlarge = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(.plain).help("Inspect full image")
                }
            }.padding(13)
            Divider()
            ZStack {
                Color(nsColor: .controlBackgroundColor)
                if let image = previewImage {
                    Image(nsImage: image).resizable().scaledToFit()
                        .overlay {
                            if let run = model.session, let p = run.action?.point {
                                GeometryReader { geo in
                                    Circle().stroke(.white, lineWidth: 6)
                                        .overlay(Circle().stroke(.red, lineWidth: 3))
                                        .frame(width: 24, height: 24)
                                        .position(
                                            x: CGFloat(p.x) * geo.size.width / CGFloat(run.screen.width),
                                            y: CGFloat(p.y) * geo.size.height / CGFloat(run.screen.height))
                                }
                            }
                        }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "rectangle.dashed").font(.system(size: 42, weight: .light))
                        Text("No window captured").font(.headline)
                        Text("Capture and upload require separate approvals.").font(.callout)
                    }.foregroundStyle(.secondary)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.quaternary))
        .frame(minHeight: 200, maxHeight: .infinity)
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                model.live ? "Before connecting" : "Try a supervised run",
                systemImage: model.live ? "hand.raised" : "cursorarrow.click.2"
            )
            .font(.title3.bold())
            if model.live {
                Text(
                    "Check setup, refresh the window list and choose a non-sensitive window. Use a disposable account. Window contents can try to mislead Claude."
                )
                Text(
                    model.provider == .api
                        ? "Paid API requests send your task, history and approved images to Anthropic. Each follow-up can bill the same images again."
                        : "Experimental • Claude Code checks your plan on send. Your task, approved steps and images go to Anthropic. Plan limits and extra usage charges may apply."
                )
            } else {
                Text(
                    "Start the demo to review a capture, a click and keyboard input. The red ring marks the proposed click on the last image."
                )
                Text("You can pause at any step. Stop discards the image and ends the task.")
            }
        }.lineSpacing(3).fixedSize(horizontal: false, vertical: true).frame(
            maxWidth: .infinity, alignment: .leading)
    }
}
