import AppKit
import Testing

@testable import ClaudeComputerUse

@MainActor struct FocusTests {
    @Test func foregroundMustStillBelongToCallerOrTargetBeforeActivation() {
        #expect(WindowGuard.canActivate(front: 1, caller: 1, target: 2))
        #expect(WindowGuard.canActivate(front: 2, caller: 1, target: 2))
        #expect(!WindowGuard.canActivate(front: 3, caller: 1, target: 2))
        #expect(!WindowGuard.canActivate(front: nil, caller: 1, target: 2))
    }

    @Test func slowActivationAndHalfReadyState() async throws {
        var tick = 0
        try await WindowGuard.awaitFocus(
            target: 2, caller: 1,
            sample: {
                tick += 1
                return (tick >= 8 ? 2 : 1, tick >= 10)
            }, wait: {})
        #expect(tick == 11)
    }

    @Test func activationFailsIfAnotherAppTakesOverOrTimeExpires() async {
        var tick = 0
        await #expect(throws: Failure.foreground) {
            try await WindowGuard.awaitFocus(
                target: 2, caller: 1,
                sample: {
                    tick += 1
                    return (3, false)
                }, wait: {})
        }
        #expect(tick == 1)
        tick = 0
        await #expect(throws: Failure.foreground) {
            try await WindowGuard.awaitFocus(
                target: 2, caller: 1,
                sample: {
                    tick += 1
                    return (nil, true)
                }, wait: {})
        }
        #expect(tick == 24)
        tick = 0
        await #expect(throws: Failure.foreground) {
            try await WindowGuard.awaitFocus(
                target: 2, caller: 1,
                sample: {
                    tick += 1
                    return tick == 1 ? (2, true) : (1, false)
                }, wait: {})
        }
        #expect(tick == 2)
    }

    @Test func cancelledActivationNeverChecksOrPosts() async {
        let pending = Task { @MainActor in
            try await WindowGuard.awaitFocus(
                target: 2, caller: 1,
                sample: {
                    Issue.record("Focus work continued after cancellation")
                    return (2, true)
                })
        }
        pending.cancel()
        await #expect(throws: CancellationError.self) { try await pending.value }
    }

    @Test func keyboardRequiresForemostStandardWindowOfTargetProcess() {
        func record(_ id: Int, _ pid: Int) -> Object {
            [
                kCGWindowNumber as String: NSNumber(value: id),
                kCGWindowOwnerPID as String: NSNumber(value: pid),
                kCGWindowLayer as String: NSNumber(value: 0),
                kCGWindowBounds as String: CGRect(x: 0, y: 0, width: 656, height: 422)
                    .dictionaryRepresentation,
            ]
        }
        let windows = [record(11, 8), record(14, 10), record(17, 10)]
        #expect(WindowGuard.keyboardWindow(in: windows, pid: 10) == 14)
        #expect(WindowGuard.keyboardWindow(in: windows, pid: 1) == nil)
        #expect(WindowGuard.keyboardWindow(in: [[:]] + windows, pid: 10) == nil)
        var missingBounds = record(14, 10)
        missingBounds.removeValue(forKey: kCGWindowBounds as String)
        #expect(WindowGuard.keyboardWindow(in: [missingBounds], pid: 10) == nil)
        var missingOwner = record(14, 10)
        missingOwner.removeValue(forKey: kCGWindowOwnerPID as String)
        #expect(WindowGuard.keyboardWindow(in: [missingOwner], pid: 10) == nil)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_CONTROL_TESTS"] == "1"))
    func ownAppKitWindowMetadataMatchesKeyboardGuard() async throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 20, y: 20, width: 656, height: 422),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = NSTextView(frame: window.contentRect(forFrameRect: window.frame))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        let id = CGWindowID(window.windowNumber)
        try await WindowGuard.awaitFocus(
            target: getpid(), caller: getpid(),
            sample: {
                let metadata = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [Object]
                return (getpid(), metadata?.first?[kCGWindowNumber as String] as? CGWindowID == id)
            })
        let info = try #require(CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [Object])
        let record = try #require(info.first)
        #expect(record[kCGWindowOwnerPID as String] as? Int32 == getpid())
        #expect(record[kCGWindowNumber as String] as? CGWindowID == id)
        #expect(record[kCGWindowLayer as String] as? Int == 0)
        let bounds = try #require(record[kCGWindowBounds as String] as? NSDictionary)
        #expect(CGRect(dictionaryRepresentation: bounds) != nil)
        #expect(WindowGuard.keyboardWindow(in: info, pid: getpid()) == id)
    }
}
