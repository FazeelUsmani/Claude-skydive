import Combine
import SwiftUI

struct WorkspaceLayout {
    static let minimum = CGSize(width: 760, height: 540)
    let size: CGSize
    var compact: Bool { size.width < 900 || size.height < 620 }
    var inset: CGFloat { compact ? 16 : 24 }
    var sidebar: CGFloat { min(312, max(242, (size.width * 0.285).rounded())) }
    var reviewHeight: CGFloat { min(255, max(204, size.height * 0.32)) }
}

extension Color {
    // A saturated accent keeps text legible on both the sidebar and the canvas.
    static let flight = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.68, green: 0.73, blue: 1, alpha: 1)
                : NSColor(srgbRed: 0.23, green: 0.27, blue: 0.74, alpha: 1)
        })
    static let actionFill = Color(red: 0.265, green: 0.305, blue: 0.79)
}

struct Workspace: View {
    @Bindable var model: Console
    @ViewState private var showingSetup = false
    @ViewState private var enlarge = false
    // Keep one clock across view updates, including when the preview sheet opens.
    @ViewState private var reviewTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var target: String { model.selected?.label ?? (model.live ? "Choose a window" : "Trip checklist") }
    private var previewImage: NSImage? {
        if model.session?.phase == .stopped { return nil }
        return model.session?.preview ?? (model.live ? nil : Self.demo)
    }
    private static let demo = (try? Sandbox().frame()).flatMap { NSImage(data: $0) }
    private var background: Color {
        scheme == .dark
            ? Color(red: 0.083, green: 0.089, blue: 0.114)
            : Color(red: 0.965, green: 0.97, blue: 0.985)
    }
    private var outline: Color { .primary.opacity(contrast == .increased ? 0.5 : 0.11) }

    var body: some View {
        GeometryReader { geo in
            let layout = WorkspaceLayout(size: geo.size)
            HStack(spacing: 0) {
                Sidebar(model: model, setup: $showingSetup, compact: layout.compact)
                    .frame(width: layout.sidebar)
                    .background(Color(nsColor: .controlBackgroundColor))
                Divider()
                VStack(alignment: .leading, spacing: layout.compact ? 12 : 18) {
                    header
                    preview(layout)
                    if let s = model.session {
                        if s.active { ReviewCountdown(session: s) }
                        Review(
                            session: s, live: model.live, provider: model.provider, target: target,
                            task: model.task
                        )
                        .frame(height: model.live ? layout.reviewHeight : (s.active ? 162 : 132))
                    } else {
                        introduction(layout)
                    }
                }
                .padding(layout.inset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(background)
            }
        }
        .tint(.flight)
        .onReceive(reviewTimer) { _ in model.expire(at: .now) }
        .sheet(isPresented: $showingSetup) { PermissionsView(model: model) }
        .sheet(isPresented: $enlarge) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(verbatim: target).font(.headline).lineLimit(2)
                    Spacer()
                    Button("Close preview") { enlarge = false }.keyboardShortcut(.cancelAction)
                }
                ScrollView([.vertical, .horizontal]) {
                    if let image = previewImage {
                        Image(nsImage: image).accessibilityLabel("Full-size window preview")
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                if let s = model.session, s.active {
                    ReviewCountdown(session: s)
                    HStack {
                        Text(s.status)
                        Spacer()
                        RunControls(session: s)
                    }
                }
            }.padding(18).frame(width: 700, height: 470)
        }
        .onChange(of: model.session?.active) { _, active in if active != true { enlarge = false } }
        .onChange(of: model.session?.warningActive) { _, warning in
            if warning == true, let session = model.session {
                AccessibilityNotification.Announcement(session.remainingDescription).post()
            }
        }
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

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.session?.status ?? (model.live ? "Set up a task" : "Offline sandbox"))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("run.status")
                Label(
                    model.live ? "Live • \(model.provider.rawValue)" : "Simulation • Nothing leaves this Mac",
                    systemImage: model.live ? "network" : "lock.fill"
                )
                .font(.callout).foregroundStyle(model.live ? Color.primary : Color.secondary)
                .lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
            if let s = model.session, s.active {
                RunControls(session: s)
            } else if model.session != nil {
                Button("New task") { model.reset() }.controlSize(.large)
            }
        }.frame(minHeight: 40)
    }

    private func preview(_ layout: WorkspaceLayout) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "macwindow").foregroundStyle(Color.flight).accessibilityHidden(true)
                Text(verbatim: target).font(.headline).lineLimit(1).truncationMode(.middle)
                    .help(target).accessibilityIdentifier("run.target")
                Spacer(minLength: 0)
                if previewImage != nil {
                    Text(model.live ? "Local preview" : "Simulated").font(.callout).foregroundStyle(.secondary)
                    Button {
                        enlarge = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 26, height: 24)
                    }
                    .buttonStyle(.borderless).help("Inspect full image").accessibilityLabel("Inspect full image")
                }
            }.padding(.horizontal, 16).frame(height: 44)
            Rectangle().fill(outline).frame(height: 1)
            ZStack {
                Color.flight.opacity(0.052)
                if let image = previewImage {
                    Image(nsImage: image).resizable().scaledToFit()
                        .accessibilityLabel(model.live ? "Latest local window image" : "Simulated trip checklist")
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay {
                            if let run = model.session, let p = run.action?.point {
                                GeometryReader { geo in
                                    Circle().stroke(.white, lineWidth: 5)
                                        .overlay(Circle().stroke(.red, lineWidth: 3))
                                        .shadow(color: .black.opacity(0.28), radius: 2)
                                        .frame(width: 24, height: 24)
                                        .position(
                                            x: CGFloat(p.x) * geo.size.width / CGFloat(run.screen.width),
                                            y: CGFloat(p.y) * geo.size.height / CGFloat(run.screen.height))
                                }.accessibilityHidden(true)
                            }
                        }
                        .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.12), radius: 10, y: 4)
                        .padding(layout.compact ? 12 : 22)
                } else if model.live, model.session == nil, let selected = model.selected {
                    TargetConsentView(model: model, target: selected)
                } else if let s = model.session, s.phase == .stopped {
                    Label(s.screenshots > 0 ? "Preview cleared" : "No pending steps", systemImage: "stop.circle")
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 9) {
                        Image(systemName: "rectangle.dashed.badge.record").font(.system(size: 32, weight: .light))
                            .foregroundStyle(Color.flight).accessibilityHidden(true)
                        Text("No window captured").font(.headline)
                        Text("Capture and upload need separate approvals.").foregroundStyle(.secondary)
                    }.multilineTextAlignment(.center).padding(.horizontal, 12)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(outline))
    }

    private func introduction(_ layout: WorkspaceLayout) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.live ? "Before you connect" : "Try a supervised task")
                .font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text(
                model.live
                    ? (model.provider == .api
                        ? "Each paid API request sends your task and approved images to Anthropic. Follow-ups resend all earlier images."
                        : "Claude Code sends your task and approved images to Anthropic. Follow-ups resend earlier images. Plan limits and extra charges may apply.")
                    : "Review a capture, click and type in a simulated checklist. Pause at any step or stop to clear the preview."
            )
            .foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            HStack {
                Label(
                    model.live ? "Check target before input" : "No permissions needed",
                    systemImage: model.live ? "scope" : "checkmark.shield"
                )
                .font(.callout.weight(.medium)).foregroundStyle(Color.flight)
                Spacer()
                Button {
                    model.start()
                } label: {
                    Label(
                        model.live ? "Review live task" : "Start demo",
                        systemImage: model.live ? "hand.raised" : "play.fill"
                    )
                    .fontWeight(.semibold).padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent).tint(.actionFill).controlSize(.large)
                .accessibilityIdentifier("task.start").disabled(!model.canStart)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
