import AppKit
import Testing

@testable import ClaudeComputerUse

private struct OverlayReadiness {
    let expectedHit: Int
    private var previousMatch = false

    init(expectedHit: Int) { self.expectedHit = expectedHit }

    mutating func observe(hit: Int, targetMatches: Bool, panelMatches: Bool) -> Bool {
        let matches = hit > 0 && hit == expectedHit && targetMatches && panelMatches
        defer { previousMatch = matches }
        return matches && previousMatch
    }
}

@MainActor struct PointerTests {
    private let frame = CGRect(x: 80, y: 120, width: 656, height: 422)
    private let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)

    @Test func diagnosticValidatesImagePixelsBeforeActivatingAnything() {
        let screen = Screen(frame: CGRect(x: -200, y: 0, width: 2400, height: 1600))
        #expect(screen.checkedPixel(x: "290", y: "200") == Pixel(x: 290, y: 200))
        #expect(screen.checkedPixel(x: "1199", y: "799") == Pixel(x: 1199, y: 799))
        #expect(screen.checkedPixel(x: "0", y: "0") == Pixel(x: 0, y: 0))
        for (x, y) in [("", "0"), ("1", "-1"), ("0.2", "5"), ("1200", "4"), ("1", "800"), ("x", "y")] {
            #expect(screen.checkedPixel(x: x, y: y) == nil)
        }
    }

    private func record(_ rect: CGRect) -> Object {
        [
            kCGWindowNumber as String: CGWindowID(73),
            kCGWindowOwnerPID as String: Int32(51),
            kCGWindowLayer as String: 0,
            kCGWindowIsOnscreen as String: true,
            kCGWindowAlpha as String: 1.0,
            kCGWindowBounds as String: rect.dictionaryRepresentation,
        ]
    }

    @Test func usesTheReviewedPointAndRejectsEveryOtherNativeHit() throws {
        let lock = WindowGuard(id: 73, pid: 51, frame: frame)
        let point = Screen(frame: frame).location(Pixel(x: 290, y: 200))
        func check(_ result: Int) throws -> CGWindowID {
            try lock.pointerWindow(at: point, screens: [primary], records: [record(frame)]) { location in
                #expect(location == CGPoint(x: 370, y: 580))
                return result
            }
        }
        #expect(try check(73) == 73)
        #expect(throws: Failure.obscured) { try check(74) }
        for invalid in [0, -1, Int(UInt32.max) + 1] {
            #expect(throws: Failure.pointerUnavailable) { try check(invalid) }
        }
    }

    @Test func scalingAndDisplayOffsetsUseThePrimaryDisplayOrigin() throws {
        let other = CGRect(x: -2600, y: 200, width: 2600, height: 1800)
        let target = CGRect(x: -2500, y: -1000, width: 2400, height: 1600)
        let lock = WindowGuard(id: 73, pid: 51, frame: target)
        let point = Screen(frame: target).location(Pixel(x: 290, y: 200))
        #expect(point == CGPoint(x: -1920, y: -600))
        let hit = try lock.pointerWindow(at: point, screens: [primary, other], records: [record(target)]) {
            #expect($0 == CGPoint(x: -1920, y: 1500))
            return 73
        }
        #expect(hit == 73)
        for screens in [[], [primary]] {
            #expect(throws: Failure.pointerUnavailable) {
                try lock.pointerWindow(at: point, screens: screens, records: [record(target)]) { _ in 73 }
            }
        }
    }

    @Test func nativeHitAloneCannotAuthorizeMissingStaleOrInconsistentMetadata() {
        let lock = WindowGuard(id: 73, pid: 51, frame: frame)
        let valid = record(frame)
        let point = CGPoint(x: 370, y: 320)
        var rejected: [[Object]] = [[], [[:]], [valid, valid], [record(frame.offsetBy(dx: 1, dy: 0))]]
        for key in valid.keys {
            var missing = valid
            missing.removeValue(forKey: key)
            rejected.append([missing])
        }
        let mismatches: Object = [
            kCGWindowNumber as String: 74, kCGWindowOwnerPID as String: 52,
            kCGWindowLayer as String: 3, kCGWindowIsOnscreen as String: false,
            kCGWindowAlpha as String: 0.0, kCGWindowBounds as String: "bad",
        ]
        for (key, value) in mismatches {
            var changed = valid
            changed[key] = value
            rejected.append([changed])
        }
        for records in rejected {
            #expect(throws: Failure.pointerUnavailable) {
                try lock.pointerWindow(at: point, screens: [primary], records: records) { _ in 73 }
            }
        }
        for bad in [CGPoint(x: 736, y: 320), CGPoint(x: CGFloat.nan, y: 320)] {
            #expect(throws: Failure.pointerUnavailable) {
                try lock.pointerWindow(at: bad, screens: [primary], records: [valid]) { _ in 73 }
            }
        }
    }

    @Test func overlayRequiresStableHitAndMetadataForEachTransition() {
        let samples: [(hit: Int, target: Bool, panel: Bool)] = [
            (73, false, true), (73, true, false), (73, true, true),
            (0, true, true), (73, true, true), (74, true, true),
            (73, true, true), (73, false, true), (73, true, true),
            (73, true, false), (73, true, true), (73, true, true),
        ]
        for expected in [73, 74] {
            var readiness = OverlayReadiness(expectedHit: expected)
            let results = samples.map { sample in
                readiness.observe(hit: sample.hit, targetMatches: sample.target, panelMatches: sample.panel)
            }
            #expect(results.dropLast().allSatisfy { !$0 })
            #expect(results.last == (expected == 73))
        }
    }

    // Test the actual Window Server hit without ever creating or posting an event.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_CONTROL_TESTS"] == "1"))
    func passThroughAndInteractiveOverlaysAtReviewedPoint() async throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.screens.first)
        let visible = screen.visibleFrame
        let bounds = CGRect(x: (visible.midX - 328).rounded(), y: (visible.midY - 211).rounded(),
                            width: 656, height: 422)
        let target = NSWindow(contentRect: bounds, styleMask: .titled, backing: .buffered, defer: false)
        target.animationBehavior = .none
        target.tabbingMode = .disallowed
        target.setFrame(bounds, display: false)
        target.orderFrontRegardless()
        defer { target.orderOut(nil) }
        let id = try #require(CGWindowID(exactly: target.windowNumber))
        try #require(id != kCGNullWindowID)
        let appKitPoint = CGPoint(x: bounds.minX + 290, y: bounds.maxY - 200)
        let frame = CGRect(x: bounds.minX, y: screen.frame.maxY - bounds.maxY, width: 656, height: 422)
        let point = Screen(frame: frame).location(Pixel(x: 290, y: 200))
        let panel = NSPanel(
            contentRect: CGRect(x: appKitPoint.x - 40, y: appKitPoint.y - 40, width: 80, height: 80),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        defer { panel.orderOut(nil) }

        // Window Server ordering, hit testing and metadata can settle on different
        // turns. Synchronize only the fixture. Never retry the guard being tested.
        let lock = WindowGuard(id: id, pid: getpid(), frame: frame)
        let panelID = try #require(CGWindowID(exactly: panel.windowNumber))
        try #require(panelID != kCGNullWindowID && panelID != id)
        enum Stage { case targetOnly, passThrough, interactive, removed }
        func settle(_ stage: Stage) async throws {
            let expected = stage == .interactive ? panelID : id
            let shown = stage == .passThrough || stage == .interactive
            var readiness = OverlayReadiness(expectedHit: Int(expected))
            let deadline = ContinuousClock.now.advanced(by: .seconds(2))
            var targetMatches = false, panelMatches = false, hitMatches = false
            repeat {
                try await Task.sleep(for: .milliseconds(25))
                let records = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [Object] ?? []
                targetMatches = lock.matchesWindow(records) && target.frame == bounds
                let overlays = CGWindowListCopyWindowInfo(.optionIncludingWindow, panelID) as? [Object]
                let onScreen = overlays?.first?[kCGWindowIsOnscreen as String] as? Bool == true
                panelMatches = overlays != nil && panel.isVisible == shown && onScreen == shown
                let hit = NSWindow.windowNumber(at: appKitPoint, belowWindowWithWindowNumber: 0)
                hitMatches = hit == Int(expected)
                if readiness.observe(hit: hit, targetMatches: targetMatches, panelMatches: panelMatches) { return }
            } while ContinuousClock.now < deadline
            throw OverlayTimeout(stage: "\(stage)", target: targetMatches, panel: panelMatches, hit: hitMatches)
        }
        try await settle(.targetOnly)
        panel.orderFrontRegardless()
        try await settle(.passThrough)
        #expect(try lock.pointerWindow(at: point) == id)
        panel.ignoresMouseEvents = false
        try await settle(.interactive)
        #expect(throws: Failure.obscured) { try lock.pointerWindow(at: point) }
        panel.orderOut(nil)
        try await settle(.removed)
        #expect(try lock.pointerWindow(at: point) == id)
    }

    private struct OverlayTimeout: Error {
        let stage: String
        let target, panel, hit: Bool
    }
}
