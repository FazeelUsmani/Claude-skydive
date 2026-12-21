import AppKit
import Observation

@MainActor protocol Driver {
    var screen: Screen { get }
    func prepareToSend() async throws
    func call(_ request: URLRequest) async throws -> Data
    func perform(_ action: Action) async throws -> Data?
}

extension Driver {
    func prepareToSend() async throws {}
}

enum Phase: Equatable { case send, review, working, done, stopped, failed }
enum StopReason: Equatable {
    case manual, timeout

    var label: String {
        switch self {
        case .manual: "Stopped"
        case .timeout: "Stopped — review timed out"
        }
    }
}

/// One main-actor transition per explicit approval. No timer or response can approve a step.
@Observable @MainActor final class Session {
    private(set) var phase: Phase = .send
    private(set) var paused = false
    private(set) var ticket = UUID()
    private(set) var image: Data?
    private(set) var preview: NSImage?
    private(set) var events: [String] = []
    private(set) var answer = ""
    private(set) var turns = 0
    private(set) var tokens = 0
    private(set) var screenshots = 0
    private(set) var error: String?
    static let timeoutSeconds = 120
    private let now: () -> ContinuousClock.Instant
    private(set) var lastInteraction: ContinuousClock.Instant
    private(set) var secondsRemaining = Session.timeoutSeconds
    private(set) var stopReason: StopReason?
    private var queue: [Call] = []
    private var messages: Messages
    private let driver: Driver
    private var work: Task<Void, Never>?

    var action: Action? { queue.first?.action }
    var active: Bool { phase == .send || phase == .review || phase == .working }
    var awaitingReview: Bool { !paused && (phase == .send || phase == .review) }
    var warningActive: Bool { active && secondsRemaining <= 30 }
    var screen: Screen { driver.screen }

    init(task: String, driver: Driver, now: @escaping () -> ContinuousClock.Instant = { .now }) {
        self.now = now
        lastInteraction = now()
        self.driver = driver
        messages = Messages(task: task)
    }

    // The timer drives the display. Check the same monotonic deadline synchronously
    // at decision points so a delayed timer cannot revive an expired approval.
    @discardableResult func updateCountdown(at time: ContinuousClock.Instant? = nil) -> Bool {
        guard active else { return false }
        let elapsed = max(.zero, lastInteraction.duration(to: time ?? now()))
        guard elapsed < .seconds(Self.timeoutSeconds) else {
            stop(.timeout)
            return false
        }
        secondsRemaining = Self.timeoutSeconds - Int(elapsed.components.seconds)
        return true
    }

    private func renew(at time: ContinuousClock.Instant) {
        ticket = UUID()
        lastInteraction = time
        secondsRemaining = Self.timeoutSeconds
    }

    func continueReviewing(_ id: UUID) {
        let time = now()
        guard id == ticket, awaitingReview, updateCountdown(at: time) else { return }
        renew(at: time)
        events.append("Review extended • approval required")
    }

    func pause() {
        guard !paused, updateCountdown() else { return }
        paused = true
        ticket = UUID()
        // An already dispatched request may finish. Cancel local work before its final input check.
        if phase == .working, action != nil { work?.cancel() }
        events.append("Paused")
    }

    func resume() {
        let time = now()
        guard paused, updateCountdown(at: time) else { return }
        paused = false
        renew(at: time)
        events.append("Resumed • review required")
    }

    func stop() { stop(.manual) }

    func blockAccess(_ reason: Failure) {
        guard active else { return }
        work?.cancel()
        error = reason.message
        finish(.failed, "Session blocked")
    }

    private func stop(_ reason: StopReason) {
        guard active else { return }
        work?.cancel()
        stopReason = reason
        finish(.stopped, reason.label)
    }

    private func finish(_ state: Phase, _ event: String) {
        phase = state
        secondsRemaining = 0
        paused = false
        ticket = UUID()
        messages = Messages(task: "")
        if state != .done || !(driver is Sandbox) {
            image = nil
            preview = nil
        }
        queue = []
        if state != .done { answer = "" }
        events.append(event)
    }

    @discardableResult func approve(_ id: UUID) -> Task<Void, Never>? {
        let time = now()
        guard id == ticket, awaitingReview, updateCountdown(at: time) else { return nil }
        renew(at: time)
        phase = .working
        let approved = ticket
        work = Task {
            defer { work = nil }
            // Even a brief pause before dispatch expires this approval.
            guard phase == .working, updateCountdown() else { return }
            if ticket != approved {
                phase = action == nil ? .send : .review
                return
            }
            do {
                try Task.checkCancellation()
                if let call = queue.first {
                    let data = try await driver.perform(call.action)
                    guard phase == .working, updateCountdown() else { return }
                    if call.action == .screenshot {
                        guard let data, !data.isEmpty, data.count <= 4_500_000 else { throw Failure.capture }
                        image = data
                        preview = NSImage(data: data)
                        if driver is Live, preview?.isValid != true { throw Failure.capture }
                        screenshots += 1
                    } else if data != nil {
                        throw Failure.invalid
                    }
                    queue.removeFirst()
                    messages.record(call, image: data, last: queue.isEmpty)
                    events.append(call.action.label)
                    phase = queue.isEmpty ? .send : .review
                } else {
                    guard turns < 10 else { throw Failure.limit }
                    try await driver.prepareToSend()
                    guard phase == .working, updateCountdown() else { return }
                    guard ticket == approved else {
                        phase = .send
                        return
                    }
                    turns += 1
                    events.append("Request \(turns) • \(screenshots) \(screenshots == 1 ? "image" : "images")")
                    let data = try await driver.call(messages.request(screen: screen))
                    try Task.checkCancellation()
                    guard phase == .working, updateCountdown() else { return }
                    (answer, queue) = try messages.receive(data, screen: screen, hasImage: image != nil)
                    tokens = messages.tokens
                    if queue.isEmpty {
                        finish(.done, "Task ended")
                    } else if turns == 10 {
                        throw Failure.limit
                    } else {
                        phase = .review
                    }
                }
            } catch {
                guard phase == .working, updateCountdown() else { return }
                if ticket != approved && error is CancellationError && action != nil {
                    phase = .review
                } else {
                    self.error = ((error as? Failure) ?? .transport).message
                    finish(.failed, "Session blocked")
                }
            }
        }
        return work
    }
}
