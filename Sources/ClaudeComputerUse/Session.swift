import Foundation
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

/// One main-actor transition per explicit approval. No timer or response can approve a step.
@Observable @MainActor final class Session {
    private(set) var phase: Phase = .send
    private(set) var paused = false
    private(set) var ticket = UUID()
    private(set) var image: Data?
    private(set) var events: [String] = []
    private(set) var answer = ""
    private(set) var turns = 0
    private(set) var tokens = 0
    private(set) var screenshots = 0
    private(set) var error: String?
    private(set) var lastInteraction = ContinuousClock.now
    private var queue: [Call] = []
    private var messages: Messages
    private let driver: Driver
    private var work: Task<Void, Never>?

    var action: Action? { queue.first?.action }
    var active: Bool { phase == .send || phase == .review || phase == .working }
    var screen: Screen { driver.screen }

    init(task: String, driver: Driver) {
        self.driver = driver
        messages = Messages(task: task)
    }

    func pause() {
        guard active, !paused else { return }
        paused = true
        ticket = UUID()
        // An already dispatched request may finish. Cancel local work before its final input check.
        if phase == .working, action != nil { work?.cancel() }
        events.append("Paused")
    }

    func resume() {
        guard active, paused else { return }
        paused = false
        ticket = UUID()
        lastInteraction = .now
        events.append("Resumed • review required")
    }

    func stop() {
        work?.cancel()
        finish(.stopped, "Stopped")
    }

    private func finish(_ state: Phase, _ event: String) {
        phase = state
        paused = false
        ticket = UUID()
        messages = Messages(task: "")
        if state != .done || !(driver is Sandbox) { image = nil }
        queue = []
        if state != .done { answer = "" }
        events.append(event)
    }

    @discardableResult func approve(_ id: UUID) -> Task<Void, Never>? {
        guard id == ticket, !paused, phase == .review || phase == .send else { return nil }
        ticket = UUID()
        lastInteraction = .now
        phase = .working
        let approved = ticket
        work = Task {
            defer { work = nil }
            // Even a brief pause before dispatch expires this approval.
            guard phase == .working else { return }
            if ticket != approved {
                phase = action == nil ? .send : .review
                return
            }
            do {
                try Task.checkCancellation()
                if let call = queue.first {
                    let data = try await driver.perform(call.action)
                    guard phase == .working else { return }
                    if call.action == .screenshot {
                        guard let data, !data.isEmpty, data.count <= 4_500_000 else { throw Failure.capture }
                        image = data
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
                    guard phase == .working else { return }
                    guard ticket == approved else {
                        phase = .send
                        return
                    }
                    turns += 1
                    events.append("Request \(turns) • \(screenshots) \(screenshots == 1 ? "image" : "images")")
                    let data = try await driver.call(messages.request(screen: screen))
                    try Task.checkCancellation()
                    guard phase == .working else { return }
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
                guard phase == .working else { return }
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
