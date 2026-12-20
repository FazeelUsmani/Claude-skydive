import Testing

@testable import ClaudeComputerUse

@MainActor struct ConsoleTests {
    @Test func demoLaunchWaitsForReviewWithoutSendingAnything() throws {
        let console = Console(openDemo: true)
        let run = try #require(console.session)
        #expect(!console.live)
        #expect(console.task == Console.sample)
        #expect(run.phase == .send)
        #expect(run.turns == 0)
        #expect(run.screenshots == 0)
    }

    @Test func offlineFirstWithoutPermissionsAndNoModeEscalation() throws {
        let console = Console()
        #expect(!console.live)
        #expect(console.canStart)
        console.start()
        let run = try #require(console.session)
        #expect(!console.canStart)
        #expect(run.phase == .send)
        #expect(run.turns == 0)
        console.expire(at: run.lastInteraction.advanced(by: .seconds(30)))
        #expect(run.active)
        console.expire(at: run.lastInteraction.advanced(by: .seconds(121)))
        #expect(run.phase == .stopped)
        console.reset()
        console.live = true
        console.prompt = "Do something"
        #expect(!console.canStart)
        console.start()
        #expect(console.session == nil)
    }

    @Test func liveRequiresBothPermissionsAndConfigurationButNoVoice() {
        #expect(Access(recording: true, input: true, key: true).ready(for: .api))
        #expect(!Access(recording: false, input: true, key: true).ready(for: .api))
        #expect(!Access(recording: true, input: false, key: true).ready(for: .api))
        #expect(!Access(recording: true, input: true, key: false).ready(for: .api))
    }
}
