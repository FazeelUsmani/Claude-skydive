import CoreGraphics
import Foundation
import Testing

@testable import ClaudeComputerUse

private func tool(_ id: String, _ action: String, _ fields: Object = [:]) -> Object {
    [
        "type": "tool_use", "name": "computer", "id": id,
        "input": fields.merging(["action": action]) { _, new in new },
    ]
}

@MainActor private final class Fixture: Driver {
    let screen = Screen(frame: CGRect(x: 0, y: 0, width: 600, height: 400))
    var batches: [[Object]] = [[tool("s1", "screenshot")]]
    var requests: [URLRequest] = []
    var actions: [Action] = []
    var suspendCall = false
    var suspendPreflight = false
    var continuation: CheckedContinuation<Void, Never>?
    var failInput = false
    var captureData = Data([1, 2, 3])
    var pendingInput = false

    func prepareToSend() async throws {
        if suspendPreflight { await withCheckedContinuation { continuation = $0 } }
    }

    func call(_ request: URLRequest) async throws -> Data {
        requests.append(request)
        if suspendCall {
            await withCheckedContinuation { continuation = $0 }
        }
        let reply: Object =
            batches.isEmpty
            ? ["stop_reason": "end_turn", "content": [["type": "text", "text": "All done"]]]
            : ["stop_reason": "tool_use", "content": batches.removeFirst()]
        return try JSONSerialization.data(withJSONObject: reply)
    }
    func perform(_ action: Action) async throws -> Data? {
        if pendingInput {
            await withCheckedContinuation { continuation = $0 }
            try Task.checkCancellation()
        }
        if failInput { throw NSError(domain: "never log remote or system details", code: 4) }
        actions.append(action)
        return action == .screenshot ? captureData : nil
    }
}

@MainActor private func step(_ session: Session) async {
    await session.approve(session.ticket)?.value
}

@MainActor struct SessionTests {
    @Test func cancelledLocalActionCannotPostAfterResumeOrStop() async throws {
        for stop in [false, true] {
            let peer = Fixture()
            peer.batches.append([tool("typing", "type", ["text": "Hello from Claude."])])
            let s = Session(task: "Offline", driver: peer)
            for _ in 0..<3 { await step(s) }
            peer.pendingInput = true
            let work = try #require(s.approve(s.ticket))
            for _ in 0..<100 where peer.continuation == nil { await Task.yield() }
            let finish = try #require(peer.continuation)
            if stop {
                s.stop()
            } else {
                s.pause()
                s.resume()
            }
            finish.resume()
            await work.value
            #expect(peer.actions == [.screenshot])
            #expect(s.phase == (stop ? .stopped : .review))
            #expect(stop ? s.image == nil : s.action == .type("Hello from Claude."))
        }
    }

    @Test func invalidImageCannotBeRetainedOrUploaded() async {
        for count in [0, 4_500_001] {
            let peer = Fixture()
            peer.captureData = Data(repeating: 0, count: count)
            let s = Session(task: "Offline", driver: peer)
            for _ in 0..<3 { await step(s) }
            #expect(s.phase == .failed && s.image == nil && s.preview == nil)
            #expect(peer.requests.count == 1)
        }
    }

    @Test func duplicateApprovalIsIgnoredAndStopClearsDecodedImage() async throws {
        let s = Session(task: "Demo", driver: Sandbox())
        let ticket = s.ticket
        let original = try #require(s.approve(ticket))
        #expect(s.approve(ticket) == nil)
        await original.value
        await step(s)
        #expect(s.turns == 1 && s.screenshots == 1 && s.preview?.isValid == true)
        s.stop()
        #expect(s.image == nil && s.preview == nil && s.action == nil)
    }
    @Test func pausingBeforeDispatchPreventsEvenAnApprovedUpload() async throws {
        let f = Fixture()
        let s = Session(task: "Review", driver: f)
        await step(s)
        await step(s)
        let ticket = s.ticket
        let pending = try #require(s.approve(ticket))
        s.pause()
        await pending.value
        #expect(s.paused)
        #expect(s.phase == .send)
        #expect(f.requests.count == 1)
        s.resume()
        await s.approve(ticket)?.value
        #expect(f.requests.count == 1)
        await step(s)
        #expect(s.phase == .done)
    }

    @Test func rejectsReplayedIDsAcrossTurns() async {
        let f = Fixture()
        f.batches.append([tool("s1", "key", ["text": "return"])])
        let s = Session(task: "Review", driver: f)
        for _ in 0..<4 { await step(s) }
        #expect(s.phase == .failed)
        #expect(f.actions == [.screenshot])
    }

    @Test func captureNeedsSeparateUploadAndEveryInputNeedsFreshReview() async throws {
        let f = Fixture()
        f.batches.append([
            tool("click1", "left_click", ["coordinate": [23, 90]]),
            tool("key1", "key", ["text": "Return"]),
        ])
        let s = Session(task: "Do a thing", driver: f)
        #expect(f.requests.isEmpty)
        await step(s)
        #expect(s.action == .screenshot)
        #expect(f.actions.isEmpty)
        let stale = s.ticket
        await step(s)
        #expect(s.phase == .send)
        #expect(s.image == Data([1, 2, 3]))
        await s.approve(stale)?.value
        #expect(f.requests.count == 1)
        await step(s)
        #expect(s.action == .click(Pixel(x: 23, y: 90), count: 1))
        #expect(f.actions == [.screenshot])
        await step(s)
        #expect(s.action == .key("return"))
        #expect(f.actions.count == 2)
        await step(s)
        #expect(f.actions.count == 3)
        #expect(f.requests.count == 2)
        await step(s)
        #expect(s.phase == .done)
        #expect(s.answer == "All done")
        #expect(s.image == nil)
        let first = try #require(f.requests.first)
        #expect(first.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(first.httpMethod == "POST")
        #expect(first.value(forHTTPHeaderField: "anthropic-beta") == "computer-use-2025-11-24")
        let body = try #require(f.requests.last?.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? Object)
        let tools = try #require(json["tools"] as? [Object])
        #expect(tools.count == 1)
        #expect(tools.first?["type"] as? String == "computer_20251124")
        #expect(tools.first?["display_width_px"] as? Int == 600)
        let messages = try #require(json["messages"] as? [Object])
        #expect(
            messages.compactMap { $0["role"] as? String } == ["user", "assistant", "user", "assistant", "user"])
        let results = try #require(messages.last?["content"] as? [Object])
        #expect(results.compactMap { $0["tool_use_id"] as? String } == ["click1", "key1"])
        let images = try #require(messages[2]["content"] as? [Object])
        let contents = try #require(images.first?["content"] as? [Object])
        let source = try #require(contents.first?["source"] as? Object)
        #expect(source["data"] as? String == "AQID")
        #expect(source["media_type"] as? String == "image/png")
    }

    @Test func pauseInvalidatesReviewAndStopIsFinal() async {
        let f = Fixture()
        let s = Session(task: "Review", driver: f)
        await step(s)
        let original = s.ticket
        s.pause()
        await step(s)
        #expect(s.paused)
        s.resume()
        await s.approve(original)?.value
        #expect(f.actions.isEmpty)
        await step(s)
        #expect(f.actions == [.screenshot])
        s.stop()
        await step(s)
        #expect(s.phase == .stopped)
        #expect(s.image == nil)
        #expect(f.requests.count == 1)
    }

    @Test func cancelledReplyCannotReopenReview() async throws {
        let f = Fixture()
        f.suspendCall = true
        let s = Session(task: "Cancel", driver: f)
        let work = try #require(s.approve(s.ticket))
        for _ in 0..<100 where f.continuation == nil { await Task.yield() }
        let resume = try #require(f.continuation)
        s.stop()
        resume.resume()
        await work.value
        #expect(s.phase == .stopped)
        #expect(s.action == nil)
    }

    @Test func resumeDuringRequestNeverDuplicatesOrApprovesInput() async throws {
        let f = Fixture()
        f.suspendCall = true
        let s = Session(task: "Wait", driver: f)
        let work = try #require(s.approve(s.ticket))
        for _ in 0..<100 where f.continuation == nil { await Task.yield() }
        let complete = try #require(f.continuation)
        s.pause()
        #expect(s.paused)
        s.resume()
        #expect(!s.paused && s.phase == .working)
        #expect(s.approve(s.ticket) == nil)
        complete.resume()
        await work.value
        #expect(s.phase == .review && !s.paused)
        #expect(f.requests.count == 1 && f.actions.isEmpty)
    }

    @Test func pauseAndImmediateResumeInvalidatePendingSend() async throws {
        let f = Fixture()
        let s = Session(task: "Wait", driver: f)
        let work = try #require(s.approve(s.ticket))
        s.pause()
        s.resume()
        await work.value
        #expect(s.phase == .send && !s.paused)
        #expect(f.requests.isEmpty)
    }

    @Test func pauseDuringAccountCheckRequiresNewApproval() async throws {
        let f = Fixture()
        f.suspendPreflight = true
        let s = Session(task: "Wait", driver: f)
        let prior = s.ticket
        let work = try #require(s.approve(prior))
        for _ in 0..<100 where f.continuation == nil { await Task.yield() }
        let complete = try #require(f.continuation)
        s.pause()
        s.resume()
        complete.resume()
        await work.value
        #expect(f.requests.isEmpty && s.turns == 0)
        #expect(s.phase == .send && !s.paused)
        #expect(s.approve(prior) == nil)
    }

    @Test func refusesBlindInputUnknownToolsDuplicateIDsAndInvalidBatchTail() async {
        var foreign = tool("z", "screenshot")
        foreign["name"] = "bash"
        for batch in [
            [tool("a", "key", ["text": "return"])], [foreign],
            [tool("s", "screenshot"), tool("s", "screenshot")],
            [tool("s", "screenshot"), tool("b", "type", ["text": "a\n"])],
        ] {
            let f = Fixture()
            f.batches = [batch]
            let s = Session(task: "Bad batch", driver: f)
            await step(s)
            #expect(s.phase == .failed)
            #expect(f.actions.isEmpty)
        }
    }

    @Test func failedExecutionStopsBatchWithoutLoggingRawErrorOrText() async {
        let f = Fixture()
        f.batches.append([tool("a", "type", ["text": "private words"]), tool("b", "key", ["text": "return"])])
        let s = Session(task: "Private task", driver: f)
        for _ in 0..<3 { await step(s) }
        f.failInput = true
        await step(s)
        await step(s)
        #expect(s.phase == .failed)
        #expect(s.image == nil)
        #expect(f.requests.count == 2)
        #expect(!s.events.joined().contains("private words"))
        #expect(!s.events.joined().contains("never log"))
    }

    @Test func enforcesRequestBudget() async {
        let f = Fixture()
        f.batches = (0..<11).map { [tool("s\($0)", "screenshot")] }
        let s = Session(task: "Loop", driver: f)
        for _ in 0..<24 { await step(s) }
        #expect(s.phase == .failed)
        #expect(f.requests.count == 10)
    }
}

@MainActor private final class ReviewClock {
    var instant = ContinuousClock.now
    func advance(_ seconds: Int) { instant = instant.advanced(by: .seconds(seconds)) }
}

@MainActor struct ReviewDeadlineTests {
    private func waitingForUpload() async throws -> (Session, Fixture, ReviewClock) {
        let clock = ReviewClock()
        let peer = Fixture()
        peer.captureData = try Sandbox().frame()
        let run = Session(task: "Synthetic review", driver: peer, now: { clock.instant })
        await step(run)
        await step(run)
        try #require(run.phase == .send && run.preview?.isValid == true)
        try #require(peer.requests.count == 1 && peer.actions == [.screenshot])
        return (run, peer, clock)
    }

    @Test(arguments: [119, 120, 121])
    func expiresAtTwoMinutesWhileAwaitingUpload(elapsed: Int) async throws {
        let (run, peer, clock) = try await waitingForUpload()
        let prior = run.ticket
        clock.advance(elapsed)
        run.updateCountdown()
        if elapsed == 119 {
            #expect(run.secondsRemaining == 1 && run.warningActive)
            #expect(run.countdown == "0:01" && run.remainingDescription == "1 second until automatic stop")
            #expect(run.phase == .send && run.ticket == prior)
            #expect(run.preview != nil && run.image != nil && run.stopReason == nil)
        } else {
            #expect(run.secondsRemaining == 0 && !run.warningActive)
            #expect(run.phase == .stopped && run.stopReason == .timeout)
            #expect(run.ticket != prior && run.approve(prior) == nil)
            #expect(run.preview == nil && run.image == nil && run.action == nil)
            #expect(run.events.last == run.status && run.status.contains("timed out"))
        }
        #expect(peer.requests.count == 1 && peer.actions == [.screenshot])
    }

    @Test func countdownRoundsUpAndWarnsOnlyInFinalThirtySeconds() async throws {
        let (run, _, clock) = try await waitingForUpload()
        #expect(run.secondsRemaining == 120 && !run.warningActive)
        #expect(run.countdown == "2:00")
        clock.advance(90)
        clock.instant = clock.instant.advanced(by: .milliseconds(-1))
        run.updateCountdown()
        #expect(run.secondsRemaining == 31 && !run.warningActive)
        clock.instant = clock.instant.advanced(by: .milliseconds(1))
        run.updateCountdown()
        #expect(run.secondsRemaining == 30 && run.warningActive)
        #expect(run.countdown == "0:30" && run.remainingDescription == "30 seconds until automatic stop")
        clock.advance(30)
        run.updateCountdown()
        #expect(run.stopReason == .timeout)
        run.stop()
        #expect(run.stopReason == .timeout)
    }

    @Test func continuingOnlyRenewsTimeAndExpiresOldReviewTickets() async throws {
        let (run, peer, clock) = try await waitingForUpload()
        let prior = run.ticket
        let image = run.image
        clock.advance(119)
        run.continueReviewing(prior)
        let renewed = run.ticket
        #expect(renewed != prior && run.secondsRemaining == 120 && !run.warningActive)
        #expect(run.phase == .send && run.image == image && run.preview != nil)
        #expect(run.approve(prior) == nil)
        clock.advance(119)
        run.continueReviewing(prior)
        run.updateCountdown()
        #expect(run.ticket == renewed && run.secondsRemaining == 1)
        #expect(peer.requests.count == 1 && peer.actions == [.screenshot])
        await run.approve(renewed)?.value
        #expect(peer.requests.count == 2 && run.phase == .done)
    }

    @Test func extendingAPendingActionNeverExecutesIt() async throws {
        let (run, peer, clock) = try await waitingForUpload()
        peer.batches.append([tool("typed", "type", ["text": "synthetic"])])
        await step(run)
        let stale = run.ticket
        clock.advance(119)
        run.continueReviewing(stale)
        #expect(run.phase == .review && run.action == .type("synthetic"))
        #expect(run.approve(stale) == nil && run.secondsRemaining == 120)
        #expect(peer.requests.count == 2 && peer.actions == [.screenshot])
        clock.advance(120)
        run.updateCountdown()
        #expect(run.action == nil && run.image == nil && run.stopReason == .timeout)
    }

    @Test func pausedClockKeepsRunningAndResumeRequiresFreshReview() async throws {
        let (run, peer, clock) = try await waitingForUpload()
        let stale = run.ticket
        clock.advance(91)
        run.pause()
        let paused = run.ticket
        run.continueReviewing(paused)
        run.updateCountdown()
        #expect(run.paused && run.ticket == paused && run.secondsRemaining == 29)
        clock.advance(28)
        run.resume()
        #expect(!run.paused && run.secondsRemaining == 120 && !run.warningActive)
        #expect(run.approve(stale) == nil && run.approve(paused) == nil)
        run.pause()
        clock.advance(120)
        run.updateCountdown()
        run.resume()
        #expect(run.phase == .stopped && run.stopReason == .timeout && run.preview == nil)
        #expect(peer.requests.count == 1 && peer.actions == [.screenshot])
    }

    @Test func deadlineWinsAgainstLateClicksBeforeTimerFires() async throws {
        for operation in ["resume", "approve", "continue"] {
            let (run, peer, clock) = try await waitingForUpload()
            if operation == "resume" { run.pause() }
            let ticket = run.ticket
            clock.advance(120)
            switch operation {
            case "resume": run.resume()
            case "approve": await run.approve(ticket)?.value
            default: run.continueReviewing(ticket)
            }
            #expect(run.stopReason == .timeout && run.phase == .stopped && run.preview == nil)
            #expect(peer.requests.count == 1 && peer.actions == [.screenshot])
        }
    }

    @Test func manualStopStaysDistinctEvenAfterTheDeadline() async throws {
        let (run, peer, clock) = try await waitingForUpload()
        let stale = run.ticket
        run.stop()
        clock.advance(121)
        run.updateCountdown()
        run.continueReviewing(stale)
        #expect(run.stopReason == .manual && run.status == "Stopped" && run.events.last == "Stopped")
        #expect(run.image == nil && run.preview == nil && run.approve(stale) == nil)
        #expect(peer.requests.count == 1 && peer.actions == [.screenshot])
    }

    @Test func cannotRenewOrDispatchAnExpiredPreflight() async throws {
        let (run, peer, clock) = try await waitingForUpload()
        peer.suspendPreflight = true
        let work = try #require(run.approve(run.ticket))
        for _ in 0..<100 where peer.continuation == nil { await Task.yield() }
        let finish = try #require(peer.continuation)
        let working = run.ticket
        clock.advance(119)
        run.continueReviewing(working)
        #expect(run.ticket == working && run.phase == .working)
        clock.advance(1)
        finish.resume()
        await work.value
        #expect(run.stopReason == .timeout && run.image == nil)
        #expect(peer.requests.count == 1)
    }

    @Test(arguments: [false, true])
    func timeoutCancelsPendingInputAndIgnoresLateReplies(pendingInput: Bool) async throws {
        let (run, peer, clock) = try await waitingForUpload()
        peer.batches.append([tool("typing", "type", ["text": "sample"])])
        if pendingInput { await step(run) }
        peer.pendingInput = pendingInput
        peer.suspendCall = !pendingInput
        let work = try #require(run.approve(run.ticket))
        for _ in 0..<100 where peer.continuation == nil { await Task.yield() }
        let finish = try #require(peer.continuation)
        clock.advance(120)
        run.updateCountdown()
        finish.resume()
        await work.value
        #expect(run.phase == .stopped && run.stopReason == .timeout && !run.paused)
        #expect(run.image == nil && run.preview == nil && run.action == nil && run.answer.isEmpty)
        #expect(peer.requests.count == 2 && peer.actions == [.screenshot])
    }
}
