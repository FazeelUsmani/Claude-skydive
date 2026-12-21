import AppKit

struct WindowGuard {
    let id: UInt32
    let pid: Int32
    let frame: CGRect

    static func canActivate(front: Int32?, caller: Int32, target: Int32) -> Bool {
        front == caller || front == target
    }

    func permits(
        id: UInt32, pid: Int32, frame: CGRect, onScreen: Bool,
        frontPID: Int32, focused: CGRect?, hitID: UInt32?
    ) -> Bool {
        refusal(
            id: id, pid: pid, frame: frame, onScreen: onScreen, frontPID: frontPID,
            focused: focused, hitID: hitID) == nil
    }

    func refusal(
        id: UInt32, pid: Int32, frame: CGRect, onScreen: Bool,
        frontPID: Int32, focused: CGRect?, hitID: UInt32?
    ) -> Failure? {
        guard id == self.id, pid == self.pid, frame == self.frame, onScreen else { return .window }
        guard frontPID == self.pid else { return .foreground }
        guard focused == self.frame else { return .focusedFrame }
        guard hitID == self.id else { return .obscured }
        return nil
    }

    static func keyboardWindow(in windows: [Object], pid: Int32) -> CGWindowID? {
        // Keyboard input requires the foremost standard window of this PID.
        for window in windows {
            guard let owner = window[kCGWindowOwnerPID as String] as? Int32 else { return nil }
            guard owner == pid else { continue }
            guard let layer = window[kCGWindowLayer as String] as? Int else { return nil }
            if layer != 0 { continue }
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                let rect = CGRect(dictionaryRepresentation: bounds), !rect.isEmpty
            else { return nil }
            return window[kCGWindowNumber as String] as? CGWindowID
        }
        return nil
    }

    @MainActor func pointerWindow(at point: CGPoint) throws -> CGWindowID {
        guard let records = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [Object]
        else { throw Failure.pointerUnavailable }
        return try pointerWindow(at: point, screens: NSScreen.screens.map(\.frame), records: records) {
            // Zero excludes no windows. Rectangles alone also include mouse-ignoring overlays.
            NSWindow.windowNumber(at: $0, belowWindowWithWindowNumber: 0)
        }
    }

    func matchesWindow(_ records: [Object]) -> Bool {
        guard records.count == 1, let record = records.first,
            record[kCGWindowNumber as String] as? CGWindowID == id,
            record[kCGWindowOwnerPID as String] as? Int32 == pid,
            record[kCGWindowLayer as String] as? Int == 0,
            record[kCGWindowIsOnscreen as String] as? Bool == true,
            let alpha = record[kCGWindowAlpha as String] as? Double, alpha > 0, alpha <= 1,
            let bounds = record[kCGWindowBounds as String] as? NSDictionary,
            CGRect(dictionaryRepresentation: bounds) == frame
        else { return false }
        return true
    }

    func pointerWindow(
        at point: CGPoint, screens: [CGRect], records: [Object], hitTest: (CGPoint) -> Int
    ) throws -> CGWindowID {
        guard matchesWindow(records), frame.contains(point),
            let primary = screens.first, primary.origin == .zero, !primary.isEmpty
        else { throw Failure.pointerUnavailable }

        // Quartz and AppKit share a primary display, but their global Y axes run in opposite directions.
        // Both use points. The image-to-window scale was already applied by Screen.location.
        guard screens.contains(where: { display in
            CGRect(x: display.minX, y: primary.maxY - display.maxY, width: display.width, height: display.height)
                .contains(point)
        }) else { throw Failure.pointerUnavailable }
        let location = CGPoint(x: point.x, y: primary.maxY - point.y)
        guard let hit = CGWindowID(exactly: hitTest(location)), hit != kCGNullWindowID
        else { throw Failure.pointerUnavailable }
        guard hit == id else { throw Failure.obscured }
        return hit
    }

    @MainActor static func awaitFocus(
        target: Int32, caller: Int32, sample: () -> (Int32?, Bool),
        wait: () async throws -> Void = { try await Task.sleep(for: .milliseconds(50)) }
    ) async throws {
        var acquired = false
        for _ in 0..<24 {
            try Task.checkCancellation()
            try await wait()
            try Task.checkCancellation()
            let (front, active) = sample()
            if front == target && active {
                if acquired { return }
                acquired = true
                continue
            }
            if acquired { throw Failure.foreground }
            if let front, front != caller && front != target { throw Failure.foreground }
        }
        throw Failure.foreground
    }
}
