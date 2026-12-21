import AppKit
import Testing

@testable import ClaudeComputerUse

@MainActor final class SampleOwner: TargetOwner {
    var processIdentifier: pid_t = 901234
    var bundleIdentifier: String? = "example.Editor"
    var localizedName: String? = "Sample Editor"
    var isTerminated = false
    var isActive = false
    func activateForCheck() -> Bool { Issue.record("Unexpected activation"); return false }
}

// No running application, TCC calls, listed windows, credentials or event posting.
@MainActor final class ConsentFixture {
    let owner = SampleOwner()
    var instant = ContinuousClock.now
    var permitted = false
    var recording = true
    var current = true
    var prompts: [String] = []
    var probes: [String] = []
    var checks = 0
    var suspended = false
    var resume: CheckedContinuation<Void, Never>?
    var error: Failure?
    var frame = CGRect(x: 5, y: 10, width: 650, height: 420)
    var alternate = SampleOwner()
    var supported = true
    var onProbe: (() -> Void)?

    func console() async -> Console {
        alternate.bundleIdentifier = "example.Other"
        let first = Target(id: 81, app: owner, label: "Sample Editor • Blank", frame: frame)
        let second = Target(id: 82, app: alternate, label: "Other", frame: frame)
        let client = ControlServices(
            general: { _ in Access(recording: self.recording, input: self.permitted, cli: true) },
            list: { [first, second] }, recording: { self.recording },
            matches: { _ in self.current }, allowed: { id in
                self.probes.append(id)
                self.onProbe?()
                return self.permitted
            },
            request: supported ? { id in self.prompts.append(id) } : nil,
            check: { _, _, _ in
                self.checks += 1
                if self.suspended { await withCheckedContinuation { self.resume = $0 } }
                if let error = self.error { throw error }
            },
            driver: { _, _, _ in Sandbox() }, now: { self.instant })
        let model = Console(controls: client)
        model.live = true
        model.access = Access(recording: true, input: true, cli: true)
        model.prompt = "Offline example"
        await model.listWindows()
        model.selection = first.id
        return model
    }
}

@MainActor struct ConsentTests {
    @Test func refreshAndTimerCannotRequestOrResurrectPermission() async {
        let fake = ConsentFixture()
        let m = await fake.console()
        m.refreshAccess()
        m.expire(at: fake.instant)
        #expect(fake.prompts.isEmpty && m.consent == .idle)
        m.requestControl(m.controlID)
        let first = m.controlID
        fake.instant = fake.instant.advanced(by: .seconds(60))
        m.expire(at: fake.instant)
        #expect(m.consent == .timedOut)
        m.requestControl(m.controlID)
        m.cancelControl(first)
        #expect(m.consent == .awaiting)
        fake.permitted = true
        fake.onProbe = { [weak m] in m?.selection = 82 }
        m.refreshAccess()
        #expect(m.selection == 82 && m.consent == .idle && !m.canStart)
        #expect(fake.checks == 0 && fake.prompts == ["example.Editor", "example.Editor"])
    }

    @Test func delayedGrantCrossingDeadlineIsIgnored() async {
        let fake = ConsentFixture()
        let m = await fake.console()
        m.requestControl(m.controlID)
        fake.permitted = true
        fake.onProbe = { [weak fake] in
            if let fake { fake.instant = fake.instant.advanced(by: .seconds(60)) }
        }
        m.pollControl()
        #expect(m.consent == .timedOut && !m.canStart && fake.checks == 0)
    }
    @Test func onlySingleBundleOptionsCanRequestConsent() throws {
        for id in ["", "*", " ", ".invalid", "app.", "app..name", "a,b", "a\nb"] {
            #expect(!TargetTrust.valid(id))
        }
        #if compiler(>=6.4.4)
            if #available(macOS 27.3, *) {
                let key = kAXTrustedCheckOptionTargetBundleIdentifier as String
                let all = kAXTrustedCheckTargetAllApplications as String
                for prompt in [false, true] {
                    #expect(TargetTrust.options(all, prompt: prompt) == nil)
                    #expect(TargetTrust.options("", prompt: prompt) == nil)
                    let options = try #require(TargetTrust.options("example.Editor", prompt: prompt))
                    #expect(options[key] as? String == "example.Editor")
                    #expect(options.count == (prompt ? 2 : 1))
                    #expect(options["AXTrustedCheckOptionPrompt"] as? Bool == (prompt ? true : nil))
                }
            }
        #endif
    }

    @Test func initialGeneralStatusIsNotNeededToRequestScopedAccess() async throws {
        let fake = ConsentFixture()
        let m = await fake.console()
        m.access.input = false
        m.requestControl(m.controlID)
        let wait = m.controlID
        fake.permitted = true
        m.checkDecision(wait)
        #expect(m.consent == .needsFocus && !m.canStart && fake.checks == 0)
        await m.checkTarget(for: wait)
        #expect(fake.checks == 0)
        await m.checkTarget(for: m.controlID)
        try #require(m.canStart)
        m.start()
        let s = try #require(m.session)
        for _ in 0..<2 { await s.approve(s.ticket)?.value }
        let id = s.ticket
        try #require(s.preview != nil)
        fake.current = false
        m.pollControl()
        #expect(s.phase == .failed && s.preview == nil && s.image == nil && s.approve(id) == nil)
        #expect(m.consent == .changed && s.turns == 1 && fake.prompts.count == 1)
    }

    @Test func onlyTheExplicitSelectedAppRequestCanPrompt() async {
        let fake = ConsentFixture()
        let m = await fake.console()
        let old = m.controlID
        m.start()
        await m.checkTarget()
        #expect(m.session == nil && fake.checks == 0 && fake.prompts.isEmpty)
        m.requestControl(m.controlID)
        m.requestControl(m.controlID)
        #expect(m.consent == .awaiting && fake.prompts == ["example.Editor"])
        #expect(!m.canStart && !m.canCheckFocus && !m.canCheckPoint)
        fake.permitted = true
        await m.checkTarget()
        #expect(fake.checks == 0)
        m.pollControl()
        #expect(m.consent == .needsFocus && m.canCheckFocus && !m.canCheckPoint)
        m.start()
        await m.checkTarget(pointer: Pixel(x: 10, y: 10))
        #expect(m.session == nil && fake.checks == 0)
        await m.checkTarget()
        #expect(m.canStart && m.canCheckPoint && fake.checks == 1)
        m.requestControl(old)
        #expect(m.consent == .verified && fake.prompts.count == 1)
        #expect(fake.probes.allSatisfy { $0 == "example.Editor" })
        m.start()
        #expect(m.session?.turns == 0 && m.session?.screenshots == 0)
    }

    @Test func existingGrantAndUnsupportedSystemsNeverPrompt() async {
        for supported in [true, false] {
            let fake = ConsentFixture()
            fake.supported = supported
            let m = await fake.console()
            #expect(m.canRequestControl == supported)
            if !supported {
                m.requestControl(m.controlID)
                #expect(!m.canStart && m.consent != .awaiting)
            }
            fake.permitted = true
            if supported {
                m.requestControl(m.controlID)
                #expect(m.consent == .needsFocus && !m.canStart)
            }
            await m.checkTarget()
            #expect(m.canStart && fake.prompts.isEmpty)
        }
    }

    @Test func denialCancelAndDeadlineCannotPromoteLateGrants() async {
        for end in [ConsentState.notGranted, .cancelled, .timedOut] {
            let fake = ConsentFixture()
            let m = await fake.console()
            m.requestControl(m.controlID)
            let waiting = m.controlID
            fake.instant = fake.instant.advanced(by: .seconds(59))
            m.pollControl()
            #expect(m.consent == .awaiting)
            if end == .cancelled {
                m.cancelControl(waiting)
            } else {
                if end == .timedOut {
                    fake.instant = fake.instant.advanced(by: .seconds(1))
                    fake.permitted = true
                }
                m.checkDecision(waiting)
            }
            fake.permitted = true
            m.pollControl()
            m.checkDecision(waiting)
            m.start()
            #expect(m.consent == end && !m.canStart && m.session == nil)
            #expect(fake.checks == 0 && fake.prompts.count == 1)
        }
    }

    @Test func invalidTargetsAndLostScreenAccessFailClosed() async {
        for cause in ["missing", "wildcard", "changed", "self", "gone", "frame", "screen"] {
            let fake = ConsentFixture()
            let m = await fake.console()
            switch cause {
            case "missing": fake.owner.bundleIdentifier = nil
            case "wildcard": fake.owner.bundleIdentifier = "*"
            case "changed": fake.owner.bundleIdentifier = "example.Replacement"
            case "self": fake.owner.processIdentifier = getpid()
            case "gone": fake.owner.isTerminated = true
            case "frame": fake.current = false
            default: fake.recording = false
            }
            m.requestControl(m.controlID)
            await m.checkTarget()
            #expect(!m.canStart && fake.prompts.isEmpty && fake.checks == 0)
        }
    }

    @Test func resetReselectAndChangedWindowInvalidateAWait() async {
        for cause in ["reset", "reselect", "refresh", "mode", "provider", "moved", "revoked"] {
            let fake = ConsentFixture()
            let m = await fake.console()
            let initial = m.controlID
            m.requestControl(initial)
            let waiting = m.controlID
            switch cause {
            case "reset": m.reset()
            case "reselect": m.selection = 82; m.selection = 81
            case "refresh": await m.listWindows()
            case "mode": m.live = false
            case "provider": m.provider = .api
            case "moved": fake.current = false
            default: fake.recording = false
            }
            fake.permitted = true
            m.pollControl()
            m.checkDecision(waiting)
            m.requestControl(initial)
            #expect(!m.canStart || !m.live)
            #expect(m.consent != .awaiting && m.consent != .needsFocus && m.consent != .verified)
            #expect(fake.prompts.count == 1 && fake.checks == 0)
        }
    }

    @Test func staleFocusCompletionCannotUnlockStart() async throws {
        for cause in ["reselect", "moved", "revoked", "reset"] {
            let fake = ConsentFixture()
            fake.permitted = true
            fake.suspended = true
            let m = await fake.console()
            let task = Task { await m.checkTarget() }
            for _ in 0..<100 where fake.resume == nil { await Task.yield() }
            let finish = try #require(fake.resume)
            switch cause {
            case "reselect": m.selection = 82; m.selection = 81
            case "moved": fake.current = false
            case "revoked": fake.permitted = false
            default: m.reset()
            }
            finish.resume()
            await task.value
            #expect(!m.canStart && m.consent != .verified && fake.prompts.isEmpty)
        }
    }

    @Test func revocationBeforeOrDuringReviewDiscardsApproval() async throws {
        for during in [true, false] {
            let fake = ConsentFixture()
            let m = await fake.console()
            fake.permitted = true
            await m.checkTarget()
            try #require(m.canStart)
            if during {
                m.start()
                let s = try #require(m.session)
                let ticket = s.ticket
                fake.permitted = false
                m.pollControl()
                #expect(!s.active && s.approve(ticket) == nil && s.turns == 0)
            } else {
                fake.permitted = false
                m.start()
                #expect(m.session == nil)
            }
            #expect(!m.canStart && m.consent == .revoked && fake.prompts.isEmpty)
        }
    }

    @Test func failedFocusOrPointCannotLeaveAPreviousCheckValid() async throws {
        let fake = ConsentFixture()
        fake.permitted = true
        let m = await fake.console()
        await m.checkTarget()
        try #require(m.canStart)
        fake.error = .obscured
        await m.checkTarget(pointer: Pixel(x: 290, y: 200))
        #expect(!m.canStart && !m.canCheckPoint && m.notice == Failure.obscured.message)
        #expect(fake.prompts.isEmpty)
    }
}
