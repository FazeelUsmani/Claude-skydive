import SwiftUI
import Testing

@testable import ClaudeComputerUse

@MainActor struct ConsoleTests {
    // Exercise the production timer on a hidden, synthetic workspace. This takes
    // two real minutes and is opt-in so the regular boundary tests stay fast.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_WALL_CLOCK"] == "1"))
    func automaticReviewTimeout() async throws {
        _ = NSApplication.shared
        let console = Console(openDemo: true)
        let run = try #require(console.session)
        for _ in 0..<2 { await run.approve(run.ticket)?.value }
        try #require(run.preview != nil && run.phase == .send)
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: WorkspaceLayout.minimum),
            styleMask: [.titled], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: Workspace(model: console))
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        defer { window.contentView = nil }
        let start = run.lastInteraction
        var warned = false
        while run.active && start.duration(to: .now) < .seconds(125) {
            try await Task.sleep(for: .milliseconds(50))
            let elapsed = start.duration(to: .now)
            if elapsed > .seconds(5) { try #require(run.secondsRemaining < 120) }
            if !warned && run.warningActive {
                print("First observed review warning after \(elapsed)")
                #expect(elapsed >= .seconds(90) && elapsed < .seconds(93))
                warned = true
            }
        }
        let elapsed = start.duration(to: .now)
        print("Observed review end after \(elapsed)")
        #expect(warned && elapsed >= .seconds(120) && elapsed < .seconds(123))
        #expect(run.stopReason == .timeout && run.image == nil && run.preview == nil)
        #expect(run.turns == 1 && run.screenshots == 1)
    }

    @Test func voiceRequiresBothGrantsAndAnExplicitStart() {
        #expect(!Access(microphone: .authorized, speech: .denied).voiceReady)
        #expect(!Access(microphone: .denied, speech: .authorized).voiceReady)
        #expect(!Access(microphone: .restricted, speech: .authorized).voiceReady)
        let console = Console()
        console.access = Access(microphone: .authorized, speech: .authorized)
        #expect(console.access.voiceReady)
        #expect(!console.voice.listening && console.session == nil)
    }

    @Test func noTargetMeansNoLiveTaskEvenWithMockPermissions() async {
        let console = Console()
        console.live = true
        console.prompt = "Write a line"
        console.access = Access(recording: true, input: true, key: true, cli: true)
        for provider in Provider.allCases {
            console.provider = provider
            console.start()
            await console.checkTarget()
            await console.checkTarget(pointer: Pixel(x: 290, y: 200))
            #expect(!console.canStart && console.session == nil && !console.loading)
        }
    }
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
        #expect(run.events.last != "Stopped")
        #expect(run.status.contains("timed out"))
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
