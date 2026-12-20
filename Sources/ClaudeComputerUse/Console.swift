import AVFoundation
import AppKit
import Observation
import Speech

struct Access {
    var recording = false
    var input = false
    var key = false
    var cli = false
    var microphone: AVAuthorizationStatus = .notDetermined
    var speech: SFSpeechRecognizerAuthorizationStatus = .notDetermined

    func ready(for provider: Provider) -> Bool { recording && input && (provider == .api ? key : cli) }
    var voiceReady: Bool { microphone == .authorized && speech == .authorized }

    static func current(for provider: Provider) -> Access {
        Access(
            recording: CGPreflightScreenCaptureAccess(), input: AXIsProcessTrusted(),
            key: provider == .api && Transport.configured,
            cli: provider == .subscription && Subscription.installed != nil,
            microphone: AVCaptureDevice.authorizationStatus(for: .audio),
            speech: SFSpeechRecognizer.authorizationStatus())
    }
}

@Observable @MainActor final class Console {
    static let sample = "Add “Pack for the coast” to the trip checklist."
    var live = false
    var provider = Provider.subscription
    var sessionKey = ""
    var prompt = ""
    var access = Access()
    var selection: CGWindowID?
    var notice = ""
    let voice = Dictation()
    private(set) var windows: [Target] = []
    private(set) var session: Session?
    private(set) var loading = false

    init(openDemo: Bool = false) {
        if openDemo { start() }
    }

    var selected: Target? { windows.first { $0.id == selection } }
    var task: String { live ? prompt.trimmingCharacters(in: .whitespacesAndNewlines) : Self.sample }
    var canStart: Bool {
        guard session == nil, !voice.listening, !loading else { return false }
        return !live || (access.ready(for: provider) && selected != nil && (1...2000).contains(task.utf8.count))
    }

    func listWindows() async {
        guard live, session == nil, !loading else { return }
        loading = true
        defer { loading = false }
        selection = nil
        windows = []
        notice = ""
        do {
            let choices = try await Target.available()
            guard live, session == nil else { return }
            windows = choices
            if windows.isEmpty { notice = "Open a regular app window and refresh." }
        } catch { notice = "Check Screen Recording, relaunch and try again." }
    }

    func start() {
        guard canStart else { return }
        if live {
            guard let selected else { return }
            session = Session(
                task: task, driver: Live(target: selected, provider: provider, sessionKey: sessionKey))
        } else {
            session = Session(task: task, driver: Sandbox())
        }
    }

    func refreshAccess() {
        access = .current(for: provider)
        if !sessionKey.isEmpty { access.key = Transport.valid(sessionKey) }
    }

    func reset() {
        voice.stop()
        session?.stop()
        session = nil
        selection = nil
        windows = []
        prompt = ""
        notice = ""
    }

    func expire(at time: ContinuousClock.Instant) {
        if let session, session.active, session.lastInteraction.duration(to: time) >= .seconds(120) {
            session.stop()
        }
    }
}
