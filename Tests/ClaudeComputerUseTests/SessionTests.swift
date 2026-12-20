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
        if failInput { throw NSError(domain: "never log remote or system details", code: 4) }
        actions.append(action)
        return action == .screenshot ? Data([1, 2, 3]) : nil
    }
}

@MainActor private func step(_ session: Session) async {
    await session.approve(session.ticket)?.value
}

@MainActor struct SessionTests {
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
