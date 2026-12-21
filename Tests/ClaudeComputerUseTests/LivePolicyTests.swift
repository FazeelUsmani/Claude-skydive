import AppKit
import Testing

@testable import ClaudeComputerUse

struct LivePolicyTests {
    @MainActor
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_CONTROL_TESTS"] == "1"))
    func approvedTypingReachesIsolatedAppKitEditor() throws {
        _ = NSApplication.shared
        let frame = CGRect(x: 0, y: 0, width: 656, height: 422)
        let editor = NSTextView(frame: frame)
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        let window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = editor
        try #require(window.makeFirstResponder(editor))
        for line in ["Hello from Claude.", "A longer line with 🎨 and café."] {
            editor.string = ""
            let action = try Action.parse(["action": "type", "text": line], screen: Screen(frame: frame))
            for event in try Live.keyboardEvents(action) {
                event.flags = []
                let key = try #require(NSEvent(cgEvent: event))
                // Only call the test editor directly. Never post to the window server.
                if key.type == .keyDown {
                    editor.keyDown(with: key)
                } else {
                    editor.keyUp(with: key)
                }
            }
            #expect(editor.string == line)
        }
    }

    @MainActor @Test func approvedTextIsEncodedIntoBalancedEventsWithoutPosting() throws {
        for text in ["Hello from Claude.", String(repeating: "abcæ🎨", count: 22)] {
            let events = try Live.keyboardEvents(.type(text))
            #expect(events.count == text.eventChunks.count * 2)
            var output = [UInt16]()
            for (index, event) in events.enumerated() {
                #expect(event.type == (index.isMultiple(of: 2) ? .keyDown : .keyUp))
                guard index.isMultiple(of: 2) else { continue }
                var units = [UniChar](repeating: 0, count: 20)
                var length = 0
                event.keyboardGetUnicodeString(
                    maxStringLength: 20, actualStringLength: &length, unicodeString: &units)
                output.append(contentsOf: units.prefix(length))
            }
            #expect(String(decoding: output, as: UTF16.self) == text)
        }
        #expect(throws: Failure.input) { try Live.keyboardEvents(.screenshot) }
    }

    @Test func targetChecksReportWhichSafeguardBlockedInput() {
        let frame = CGRect(x: 10, y: 20, width: 656, height: 422)
        let target = WindowGuard(id: 3, pid: 5, frame: frame)
        func check(_ front: Int32 = 5, _ focused: CGRect? = nil, _ hit: UInt32? = 3) -> Failure? {
            target.refusal(
                id: 3, pid: 5, frame: frame, onScreen: true, frontPID: front,
                focused: focused ?? frame, hitID: hit)
        }
        #expect(check() == nil)
        #expect(check(4) == .foreground)
        #expect(check(5, frame.offsetBy(dx: 1, dy: 0)) == .focusedFrame)
        #expect(check(5, frame, 4) == .obscured)
        #expect(check(5, frame, nil) == .obscured)
    }

    @Test func blocksRedirectsAndHTTPFailuresWithoutEchoingResponse() throws {
        let payload = Data("private response".utf8)
        for status in [301, 307, 401, 429, 500] {
            #expect(throws: Failure.api(status)) { try Transport.checked(payload, status: status) }
        }
        #expect(try Transport.checked(payload, status: 200) == payload)
    }

    @Test func unicodeEventsAreBoundedAndNeverSplitASurrogatePair() {
        let text = String(repeating: "a", count: 19) + "🎨" + String(repeating: "é", count: 55)
        let parts = text.eventChunks
        #expect(parts.allSatisfy { $0.count <= 20 })
        #expect(parts.map { String(decoding: $0, as: UTF16.self) }.joined() == text)
    }
}
