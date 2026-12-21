import AppKit
import ApplicationServices
@preconcurrency import ScreenCaptureKit

@MainActor struct Target: Identifiable {
    let id: CGWindowID
    let app: any TargetOwner
    let label: String
    let frame: CGRect
    let pid: pid_t
    let bundleID: String

    init(id: CGWindowID, app: any TargetOwner, label: String, frame: CGRect) {
        self.id = id
        self.app = app
        self.label = label
        self.frame = frame
        pid = app.processIdentifier
        bundleID = app.bundleIdentifier ?? ""
    }

    var ownerIsCurrent: Bool {
        id != kCGNullWindowID && pid > 0 && pid != getpid() && !app.isTerminated
            && app.processIdentifier == pid && TargetTrust.valid(bundleID) && app.bundleIdentifier == bundleID
    }

    func matchesCurrentWindow() -> Bool {
        guard ownerIsCurrent, !frame.isEmpty,
            let records = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [Object]
        else { return false }
        return WindowGuard(id: id, pid: pid, frame: frame).matchesWindow(records)
    }

    static func available() async throws -> [Target] {
        guard CGPreflightScreenCaptureAccess() else { throw Failure.access }
        let contents = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        return contents.windows.compactMap { window in
            guard let owner = window.owningApplication, owner.processID != getpid(),
                let app = NSRunningApplication(processIdentifier: owner.processID),
                app.activationPolicy == .regular, app.bundleIdentifier == owner.bundleIdentifier,
                TargetTrust.valid(owner.bundleIdentifier), window.windowLayer == 0,
                window.frame.width >= 120, window.frame.height >= 100,
                ![
                    "com.apple.systempreferences", "com.apple.Terminal", "com.apple.keychainaccess",
                    "com.apple.Passwords", "com.googlecode.iterm2",
                ].contains(owner.bundleIdentifier)
            else { return nil }
            let label = "\(owner.applicationName) • \(window.title ?? "Window")  #\(window.windowID)"
            return Target(id: window.windowID, app: app, label: label, frame: window.frame)
        }
    }
}

@MainActor final class Live: Driver {
    private let target: Target
    private let provider: Provider
    private let sessionKey: String
    private let cli: URL?
    private var verified: Subscription.Verified?
    let screen: Screen

    init(target: Target, provider: Provider, sessionKey: String) {
        self.target = target
        self.provider = provider
        self.sessionKey = provider == .api ? sessionKey : ""
        self.cli = provider == .subscription ? Subscription.installed : nil
        self.screen = Screen(frame: target.frame)
    }

    func prepareToSend() async throws {
        try checkAccess()
        if provider == .subscription {
            verified = nil
            guard let cli else { throw Failure.cli }
            verified = try await Subscription(executable: cli).verifyPlan()
        }
    }

    func call(_ request: URLRequest) async throws -> Data {
        try checkAccess()
        switch provider {
        case .api: return try await Transport.send(request, sessionKey: sessionKey)
        case .subscription:
            guard let plan = verified else { throw Failure.plan }
            verified = nil
            return try await plan.send(request)
        }
    }

    private func checkAccess() throws {
        guard AXIsProcessTrusted(), CGPreflightScreenCaptureAccess() else { throw Failure.access }
        guard target.matchesCurrentWindow() else { throw Failure.window }
        guard TargetTrust.allowed(target.bundleID) else { throw Failure.targetAccess }
    }

    private func currentWindow() async throws -> SCWindow {
        try checkAccess()
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == target.id }),
            window.owningApplication?.processID == target.pid,
            window.owningApplication?.bundleIdentifier == target.bundleID, window.frame == target.frame,
            window.isOnScreen, window.windowLayer == 0
        else { throw Failure.window }
        try checkAccess()
        return window
    }

    private func capture() async throws -> Data {
        let window = try await currentWindow()
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = screen.width
        config.height = screen.height
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.scalesToFit = true
        config.preservesAspectRatio = false
        if #available(macOS 14.2, *) { config.includeChildWindows = false }
        try Task.checkCancellation()
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        try Task.checkCancellation()
        guard image.width == screen.width, image.height == screen.height else { throw Failure.capture }
        return try png(image)
    }

    // A foreground handshake can take more than one run-loop turn. Never activate again
    // if the user changes apps. All final window checks still run after activation.
    private func focusTarget() async throws -> SCWindow {
        _ = try await currentWindow()
        try Task.checkCancellation()
        // Enumerating windows suspends. Do not take focus back from an unrelated app.
        guard
            WindowGuard.canActivate(
                front: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                caller: getpid(), target: target.pid
            )
        else { throw Failure.foreground }
        if !target.app.isActive {
            guard target.app.activateForCheck() else { throw Failure.foreground }
        }
        try await WindowGuard.awaitFocus(
            target: target.pid, caller: getpid(),
            sample: {
                let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
                guard pid == self.target.pid, self.target.app.isActive else { return (pid, false) }
                // Window Server can report an active app before the window record is available.
                let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, self.target.id) as? [Object]
                let ready = info?.first?[kCGWindowNumber as String] as? CGWindowID == self.target.id
                return (pid, ready)
            })
        let window = try await currentWindow()
        try Task.checkCancellation()
        return window
    }

    // No screen capture, provider request or event posting on this path.
    func checkTarget(pointer: Pixel? = nil) async throws {
        if let pointer, !screen.contains(pointer) { throw Failure.pointerUnavailable }
        let window = try await focusTarget()
        try verifyFocus(window, at: pointer.map(screen.location))
    }

    func perform(_ action: Action) async throws -> Data? {
        do {
            if action == .screenshot { return try await capture() }
            let window = try await focusTarget()
            let position = action.point.map(screen.location)
            let events = try inputEvents(action, at: position)
            try verifyFocus(window, at: position)
            try Task.checkCancellation()
            // No suspension between the final checks and the bounded down/up event sequence.
            for event in events {
                event.flags = []
                if event.type == .mouseMoved {
                    event.post(tap: .cghidEventTap)
                } else {
                    event.postToPid(target.pid)
                }
            }
            return nil
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw (error as? Failure) ?? (action == .screenshot ? Failure.capture : Failure.input)
        }
    }

    private func verifyFocus(_ window: SCWindow, at point: CGPoint?) throws {
        try checkAccess()
        let app = AXUIElementCreateApplication(target.pid)
        AXUIElementSetMessagingTimeout(app, 0.35)
        let focused = try element(app, kAXFocusedWindowAttribute)
        let origin = try geometry(focused, kAXPositionAttribute, .cgPoint, CGPoint.zero)
        let size = try geometry(focused, kAXSizeAttribute, .cgSize, CGSize.zero)
        if point == nil {
            let field = try element(app, kAXFocusedUIElementAttribute)
            var subrole: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(field, kAXSubroleAttribute as CFString, &subrole)
            guard result == .success || result == .attributeUnsupported || result == .noValue,
                subrole as? String != kAXSecureTextFieldSubrole
            else { throw Failure.input }
        }
        let lock = WindowGuard(id: target.id, pid: target.pid, frame: target.frame)
        let hit: CGWindowID?
        if let point {
            hit = try lock.pointerWindow(at: point)
        } else {
            hit = frontmostKeyboardWindow()
        }
        if let refusal =
            lock.refusal(
                id: window.windowID, pid: window.owningApplication?.processID ?? -1,
                frame: window.frame, onScreen: window.isOnScreen,
                frontPID: NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1,
                focused: CGRect(origin: origin, size: size), hitID: hit)
        {
            throw refusal
        }
        let modifiers: CGEventFlags = [
            .maskCommand, .maskControl, .maskAlternate, .maskShift, .maskSecondaryFn,
        ]
        guard CGEventSource.flagsState(.combinedSessionState).intersection(modifiers).isEmpty,
            NSEvent.pressedMouseButtons == 0
        else { throw Failure.input }
    }

    private func frontmostKeyboardWindow() -> CGWindowID? {
        guard
            let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements],
                kCGNullWindowID) as? [Object]
        else { return nil }
        return WindowGuard.keyboardWindow(in: windows, pid: target.pid)
    }

    private func element(_ parent: AXUIElement, _ attribute: String) throws -> AXUIElement {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(parent, attribute as CFString, &value)
        if result == .apiDisabled { throw Failure.targetAccess }
        guard result == .success,
            let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { throw Failure.focusUnavailable }
        return value as! AXUIElement
    }

    private func geometry<T>(_ window: AXUIElement, _ name: String, _ type: AXValueType, _ initial: T) throws
        -> T
    {
        var raw: CFTypeRef?
        var value = initial
        guard AXUIElementCopyAttributeValue(window, name as CFString, &raw) == .success,
            let raw, CFGetTypeID(raw) == AXValueGetTypeID(),
            withUnsafeMutablePointer(to: &value, { AXValueGetValue(raw as! AXValue, type, $0) })
        else { throw Failure.focusUnavailable }
        return value
    }

    static func keyboardEvents(_ action: Action) throws -> [CGEvent] {
        func keyboard(_ code: CGKeyCode, _ units: [UInt16] = []) throws -> [CGEvent] {
            try [true, false].map { down in
                guard let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
                else { throw Failure.input }
                if !units.isEmpty {
                    e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                }
                return e
            }
        }
        switch action {
        case .type(let text): return try text.eventChunks.flatMap { try keyboard(0, $0) }
        case .key(let name):
            guard let code = Action.keyCodes[name] else { throw Failure.input }
            return try keyboard(code)
        default: throw Failure.input
        }
    }

    private func inputEvents(_ action: Action, at point: CGPoint?) throws -> [CGEvent] {
        if point == nil { return try Self.keyboardEvents(action) }
        guard let point, target.frame.contains(point),
            let move = CGEvent(
                mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        else { throw Failure.input }
        var events = [move]
        switch action {
        case .move: break
        case .click(_, let count):
            for index in 1...count {
                for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                    guard
                        let e = CGEvent(
                            mouseEventSource: nil, mouseType: type, mouseCursorPosition: point,
                            mouseButton: .left)
                    else { throw Failure.input }
                    e.setIntegerValueField(.mouseEventClickState, value: Int64(index))
                    events.append(e)
                }
            }
        case .scroll(_, let amount):
            guard
                let e = CGEvent(
                    scrollWheelEvent2Source: nil, units: .line, wheelCount: 1,
                    wheel1: Int32(amount), wheel2: 0, wheel3: 0)
            else { throw Failure.input }
            e.location = point
            events.append(e)
        default: throw Failure.input
        }
        return events
    }
}

extension String {
    var eventChunks: [[UInt16]] {
        var chunks: [[UInt16]] = []
        var part: [UInt16] = []
        for scalar in unicodeScalars {
            let units = scalar.utf16
            if part.count + units.count > 20 {
                chunks.append(part)
                part = []
            }
            part.append(contentsOf: units)
        }
        if !part.isEmpty { chunks.append(part) }
        return chunks
    }
}
