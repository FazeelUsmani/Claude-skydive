import Foundation
import Testing

@testable import ClaudeComputerUse

struct SubscriptionTests {
    let screen = Screen(frame: CGRect(x: 0, y: 0, width: 800, height: 480))
    let signedIn =
        #"{"loggedIn":true,"authMethod":"claude.ai","apiProvider":"firstParty","subscriptionType":"max"}"#
    let capture = #"{"summary":"Check the window","action":{"action":"screenshot"}}"#

    func stream(_ reply: String) throws -> Data {
        try JSONSerialization.data(
            withJSONObject: [
                "type": "result", "subtype": "success", "is_error": false, "result": reply,
            ] as Object)
    }

    @Test func routesAreIndependent() {
        let setup = Access(recording: true, input: true, cli: true)
        #expect(setup.ready(for: .subscription))
        #expect(!setup.ready(for: .api))
        #expect(!Access(recording: true, input: true, key: true).ready(for: .subscription))
        #expect(!Access(recording: true, cli: true).ready(for: .subscription))
        #expect(!Access(input: true, cli: true).ready(for: .subscription))
    }

    @Test func requiresAnExplicitClaudePlan() {
        #expect(Subscription.accepts(Data(signedIn.utf8)))
        for (before, after) in [
            ("true", "false"), ("true", "1"), ("claude.ai", "api_key"), ("firstParty", "bedrock"), ("max", "free"),
            ("max", "unknown"),
        ] {
            #expect(!Subscription.accepts(Data(signedIn.replacingOccurrences(of: before, with: after).utf8)))
        }
        #expect(!Subscription.accepts(Data()))
    }

    @Test func imagesStayStructuredAndResultsUseCommonValidation() throws {
        var messages = Messages(task: "Mock draft")
        let reply = try Subscription.decode(stream(capture))
        let (_, calls) = try messages.receive(reply, screen: screen, hasImage: false)
        let call = try #require(calls.first)
        #expect(call.action == .screenshot)
        let image = Data([1, 2, 3])
        messages.record(call, image: image, last: true)
        let input = try Subscription.encode(messages.request(screen: screen))
        #expect(input.last == 10)
        let json = try #require(try JSONSerialization.jsonObject(with: input) as? Object)
        let message = try #require(json["message"] as? Object)
        let parts = try #require(message["content"] as? [Object])
        let text = parts.compactMap { $0["text"] as? String }.joined()
        #expect(text.contains("Mock draft") && text.contains("800") && text.contains("480"))
        #expect(!text.contains(image.base64EncodedString()))
        let source = try #require(parts.last?["source"] as? Object)
        #expect(source["data"] as? String == image.base64EncodedString())
        let finish = try Subscription.decode(stream(#"{"summary":"Finished","done":true}"#))
        let (summary, rest) = try messages.receive(finish, screen: screen, hasImage: true)
        #expect(summary == "Finished" && rest.isEmpty)
    }

    @Test func rejectAmbiguousResultsAndUnapprovedTools() throws {
        for value in [
            "plain prose", "{}", #"{"done":1,"summary":"x"}"#, #"{"done":true,"summary":"x","action":{}}"#,
        ] {
            #expect(throws: Failure.invalid) { try Subscription.decode(stream(value)) }
        }
        let result = try stream(capture)
        #expect(throws: Failure.invalid) {
            try Subscription.decode(result + Data([10]) + result)
        }
        #expect(throws: Failure.invalid) {
            try Subscription.decode(
                Data("{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"tool_use\"}]}}\n".utf8)
                    + result)
        }
        for action in [#"{"action":"shell"}"#, #"{"action":"left_click","coordinate":[10,10]}"#] {
            var messages = Messages(task: "Mock draft")
            let reply = try Subscription.decode(stream(#"{"summary":"x","action":\#(action)}"#))
            #expect(throws: Failure.invalid) {
                try messages.receive(reply, screen: screen, hasImage: false)
            }
        }
    }

    @Test func subscriptionUsageNoticeDoesNotHideTheReviewedProposal() throws {
        let events = """
        {"type":"system","subtype":"ui_invalidate"}
        {"type":"system","subtype":"init"}
        {"type":"assistant","message":{"content":[{"type":"text","text":"proposal"}]}}
        {"type":"rate_limit_event","rate_limit_info":{"status":"allowed"}}

        """
        let output = try Data(events.utf8) + stream(capture)
        var messages = Messages(task: "Mock draft")
        let (_, calls) = try messages.receive(Subscription.decode(output), screen: screen, hasImage: false)
        #expect(calls.count == 1 && calls.first?.action == .screenshot)
        #expect(throws: Failure.invalid) { try Subscription.decode(Data(events.utf8)) }
    }

    func withFixture(_ script: String, test: (URL) async throws -> Void) async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try ("#!/bin/sh\nset -eu\n" + script).write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        try await test(url)
    }

    @Test func mockCLIReceivesOnlyReviewedInputOnStdin() async throws {
        let response = String(decoding: try stream(capture), as: UTF8.self)
        try await withFixture(
            """
            test -z "${ANTHROPIC_API_KEY:-}${CLAUDE_CODE_OAUTH_TOKEN:-}"
            test "${USER:-}" = "$(/usr/bin/id -un)"
            case "$*" in
            *"auth status --json"*) echo '\(signedIn)'; exit 0 ;;
            *"Mock draft"*) exit 4 ;;
            esac
            case "$*" in *"--safe-mode"*"--restricted"*"--strict-mcp-config"*"--tools  "*"--no-session-persistence"*) ;; *) exit 5 ;; esac
            /usr/bin/grep -q "Mock draft"
            echo '\(response)'
            """
        ) { url in
            var messages = Messages(task: "Mock draft")
            let data = try await Subscription(executable: url).verifyPlan().send(messages.request(screen: screen))
            let (_, calls) = try messages.receive(data, screen: screen, hasImage: false)
            #expect(calls.first?.action == .screenshot)
        }
    }

    @Test func wrongAccountFailsBeforePrompt() async throws {
        try await withFixture(
            """
            case "$*" in
            *"auth status --json"*) echo '{"loggedIn":false}' ;;
            *) exit 8 ;;
            esac
            """
        ) { url in
            let request = try Messages(task: "Mock draft").request(screen: screen)
            await #expect(throws: Failure.plan) {
                try await Subscription(executable: url).verifyPlan().send(request)
            }
        }
    }

    @Test func stopCancelsChildProcess() async throws {
        try await withFixture("exec /bin/sleep 15") { url in
            let task = Task { try await CLIProcess.run(url, arguments: [], input: Data()) }
            try await Task.sleep(for: .milliseconds(100))
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
        }
    }

    @Test func imageSizedInputAndBoundedOutput() async throws {
        let bytes = Data(repeating: 65, count: 262_144)
        try await withFixture("exec /bin/cat") { url in
            let result = try await CLIProcess.run(url, arguments: [], input: bytes)
            #expect(result == bytes)
            await #expect(throws: Failure.limit) {
                try await CLIProcess.run(url, arguments: [], input: Data(repeating: 65, count: 1_000_001))
            }
        }
    }

    @Test func childClosingInputDoesNotCrashOrReturnPartialResults() async throws {
        try await withFixture("exit 3") { url in
            await #expect(throws: Failure.cli) {
                try await CLIProcess.run(url, arguments: [], input: Data(repeating: 65, count: 262_144))
            }
        }
    }
}
