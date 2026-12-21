import AVFoundation
import AppKit
import Observation
import Speech

struct Access {
    static var controlName: String {
        if #available(macOS 27.3, *) { return "System & App Protection Override" }
        return "Accessibility"
    }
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
    var live = false { didSet { if oldValue != live { invalidateControl() } } }
    var provider = Provider.subscription { didSet { if oldValue != provider { invalidateControl() } } }
    var sessionKey = ""
    var prompt = ""
    var access = Access()
    var selection: CGWindowID? {
        didSet { if selection != oldValue { invalidateControl() } }
    }
    var notice = ""
    let voice = Dictation()
    private(set) var windows: [Target] = []
    private(set) var session: Session?
    private(set) var loading = false

    private let controls: ControlServices
    private(set) var controlID = UUID()
    private(set) var consent = ConsentState.idle
    private var deadline: ContinuousClock.Instant?
    private var focusTask: Task<Void, Error>?

    init(openDemo: Bool = false, controls: ControlServices = .system) {
        self.controls = controls
        if openDemo { start() }
    }

    var selected: Target? { windows.first { $0.id == selection } }
    var task: String { live ? prompt.trimmingCharacters(in: .whitespacesAndNewlines) : Self.sample }
    var canStart: Bool {
        guard session == nil, !voice.listening, !loading else { return false }
        return !live || (access.ready(for: provider) && selected != nil && consent == .verified
            && (1...2000).contains(task.utf8.count))
    }

    func listWindows() async {
        guard live, session == nil, !loading else { return }
        loading = true
        defer { loading = false }
        selection = nil
        invalidateControl()
        let id = controlID
        windows = []
        notice = ""
        do {
            let choices = try await controls.list()
            guard live, session == nil, id == controlID else { return }
            windows = choices
            if windows.isEmpty { notice = "Open a regular app window and refresh." }
        } catch {
            if id == controlID { notice = "Check Screen Recording, relaunch and try again." }
        }
    }

    func start() {
        guard canStart else { return }
        if live {
            guard let selected, validate(selected, requireControl: true) else { return }
            session = Session(
                task: task, driver: controls.driver(selected, provider, sessionKey))
        } else {
            session = Session(task: task, driver: Sandbox())
        }
    }

    var scopedRequestsAvailable: Bool { controls.request != nil }
    var canCheckFocus: Bool {
        live && session == nil && !loading && !voice.listening && access.recording
            && selected != nil && consent != .awaiting && consent != .changed
    }
    var canRequestControl: Bool {
        scopedRequestsAvailable && canCheckFocus && consent != .verified && consent != .needsFocus
    }
    var canCheckPoint: Bool { canCheckFocus && consent == .verified }

    private func transition(_ state: ConsentState) {
        controlID = UUID()
        consent = state
        deadline = nil
        notice = ""
    }

    private func invalidateControl() {
        focusTask?.cancel()
        if consent == .verified { session?.blockAccess(.window) }
        transition(.idle)
    }

    private func reject(_ reason: Failure) {
        focusTask?.cancel()
        session?.blockAccess(reason)
        if reason == .window { transition(.changed) }
        else if consent == .verified || consent == .needsFocus || reason == .access { transition(.revoked) }
        else { transition(.notGranted) }
    }

    private func validate(_ target: Target, requireControl: Bool) -> Bool {
        guard controls.recording() else { reject(.access); return false }
        guard target.ownerIsCurrent, controls.matches(target) else { reject(.window); return false }
        if requireControl && !controls.allowed(target.bundleID) { reject(.targetAccess); return false }
        return true
    }

    // The only entry point for a control prompt. The button captures the identity
    // of this particular selection, even if the user later selects the same ID.
    func requestControl(_ id: UUID) {
        guard id == controlID, canRequestControl, let selected, let request = controls.request,
            validate(selected, requireControl: false)
        else { return }
        let allowed = controls.allowed(selected.bundleID)
        guard id == controlID, canRequestControl else { return }
        if allowed {
            transition(.needsFocus)
            return
        }
        transition(.awaiting)
        deadline = controls.now().advanced(by: .seconds(60))
        request(selected.bundleID)
    }

    func cancelControl(_ id: UUID) {
        guard id == controlID, consent == .awaiting else { return }
        transition(.cancelled)
    }

    func checkDecision(_ id: UUID) {
        guard id == controlID, consent == .awaiting else { return }
        pollControl()
        if id == controlID { transition(.notGranted) }
    }

    // No callbacks, window activation or replay of the previous operation. A
    // negative preflight alone cannot distinguish a pending prompt from denial.
    func pollControl() {
        guard live, let selected else { return }
        if consent == .awaiting {
            let id = controlID
            guard let deadline, controls.now() < deadline else { transition(.timedOut); return }
            guard validate(selected, requireControl: false) else { return }
            let allowed = controls.allowed(selected.bundleID)
            guard id == controlID else { return }
            guard controls.now() < deadline else { transition(.timedOut); return }
            if allowed { transition(.needsFocus) }
        } else if (consent == .needsFocus || consent == .verified) && session?.active != false {
            _ = validate(selected, requireControl: true)
        }
    }

    func checkTarget(pointer: Pixel? = nil, for selectionID: UUID? = nil) async {
        guard (selectionID == nil || selectionID == controlID), !Task.isCancelled,
            pointer == nil ? canCheckFocus : canCheckPoint, let selected,
            validate(selected, requireControl: true)
        else { return }
        let id = controlID
        loading = true
        defer { loading = false; focusTask = nil }
        notice = pointer == nil ? "Checking window focus…" : "Checking pointer destination…"
        let check = Task { [controls, provider] in
            try Task.checkCancellation()
            try await controls.check(selected, provider, pointer)
        }
        focusTask = check
        do {
            try await withTaskCancellationHandler { try await check.value } onCancel: { check.cancel() }
            guard live, controlID == id else { return }
            try Task.checkCancellation()
            guard validate(selected, requireControl: true) else { return }
            transition(.verified)
            access.input = true
            if let pointer {
                notice = "Window verified at (\(pointer.x), \(pointer.y)). No input sent."
            } else {
                notice = "Window and focus verified. No input sent."
            }
        } catch {
            guard live, controlID == id else { return }
            if let reason = error as? Failure, [.targetAccess, .access, .window].contains(reason) {
                reject(reason)
                return
            }
            transition(.idle)
            notice = ((error as? Failure) ?? .focusUnavailable).message
        }
    }

    func refreshAccess() {
        access = controls.general(provider)
        if !sessionKey.isEmpty { access.key = Transport.valid(sessionKey) }
        pollControl()
    }

    func reset() {
        voice.stop()
        session?.stop()
        invalidateControl()
        session = nil
        selection = nil
        windows = []
        prompt = ""
        notice = ""
    }

    func expire(at time: ContinuousClock.Instant) {
        session?.updateCountdown(at: time)
        pollControl()
    }
}
