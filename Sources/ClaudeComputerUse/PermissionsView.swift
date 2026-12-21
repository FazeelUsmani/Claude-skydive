import AVFoundation
import Speech
import SwiftUI

struct PermissionsView: View {
    @Bindable var model: Console
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Permissions & setup", systemImage: "lock.shield").font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Connection").font(.headline)
                    Picker("Account", selection: $model.provider) {
                        ForEach(Provider.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden()
                    if model.provider == .subscription {
                        Label(
                            model.access.cli ? "Claude Code installed" : "Claude Code required",
                            systemImage: "terminal"
                        )
                        .font(.headline)
                        Text(
                            "Experimental • Sign in separately with your Claude plan in Claude Code. The first approved send checks your subscription. Extra usage may cost money. No automatic API fallback."
                        )
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack {
                            SecureField("Anthropic API key", text: $model.sessionKey)
                                .textFieldStyle(.roundedBorder)
                                .onChange(of: model.sessionKey) { _, value in
                                    model.access.key =
                                        value.isEmpty ? Transport.configured : Transport.valid(value)
                                }
                            if !model.sessionKey.isEmpty {
                                Button("Clear") { model.sessionKey = "" }
                            }
                            Text(model.access.key ? "Configured" : "Required").foregroundStyle(.secondary)
                        }
                        Text(
                            "Paid separately. A key entered here stays in memory until cleared or the app quits. An empty field uses ANTHROPIC_API_KEY from launch. Never include secrets in tasks."
                        )
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Divider()
                    Text("Mac access").font(.headline)
                    Text(
                        "In System Settings → Privacy & Security, allow Claude Computer Use only for the features you want. Quit and reopen the same app bundle after a change."
                    )
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    status(
                        "Screen Recording", model.access.recording ? "Allowed" : "Required",
                        ready: model.access.recording, symbol: "rectangle.dashed.badge.record"
                    ) {
                        _ = CGRequestScreenCaptureAccess()
                        refresh()
                    }
                    status(
                        Access.controlName, model.access.input ? "Check target" : "Required",
                        ready: model.access.input, symbol: "cursorarrow.motionlines", requestable: false
                    ) {}
                    Text(
                        model.scopedRequestsAvailable
                            ? "Close this sheet. In Live, select a window and request access only for that app. General access does not verify a target."
                            : "This build or Mac cannot request access to one app. Use Sandbox if you need per-app consent."
                    )
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("Show this app in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }.help("Locate the exact app bundle for System Settings")
                    Divider()
                    Text("Optional dictation").font(.headline)
                    Text(
                        "Uses the Mac’s microphone and on-device speech recognition for up to 30 seconds. Only the reviewed transcript becomes part of a task."
                    )
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    status(
                        "Microphone", voiceStatus(microphone: true), ready: model.access.microphone == .authorized,
                        symbol: "mic", requestable: model.access.microphone == .notDetermined
                    ) {
                        Task {
                            _ = await AVCaptureDevice.requestAccess(for: .audio)
                            refresh()
                        }
                    }
                    status(
                        "Speech Recognition", voiceStatus(microphone: false),
                        ready: model.access.speech == .authorized,
                        symbol: "waveform", requestable: model.access.speech == .notDetermined
                    ) {
                        SFSpeechRecognizer.requestAuthorization { @Sendable _ in
                            Task { @MainActor in model.refreshAccess() }
                        }
                    }
                }.padding(5)
            }
            Divider()
            HStack {
                Button("Privacy & Security") {
                    NSWorkspace.shared.open(
                        URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
                }
                Button("Refresh", action: refresh)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 540, height: 490).onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func status(
        _ title: String, _ value: String, ready: Bool, symbol: String, requestable: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Text(value).foregroundStyle(ready ? Color.flight : .secondary)
            if !ready && requestable {
                Button("Request", action: action).accessibilityLabel("Request " + title)
            }
        }
    }

    private func voiceStatus(microphone: Bool) -> String {
        if microphone {
            switch model.access.microphone {
            case .authorized: return "Allowed"
            case .notDetermined: return "Not requested"
            case .restricted: return "Restricted"
            default: return "Denied"
            }
        }
        switch model.access.speech {
        case .authorized: return "Allowed"
        case .notDetermined: return "Not requested"
        case .restricted: return "Restricted"
        default: return "Denied"
        }
    }
    private func refresh() { model.refreshAccess() }
}
