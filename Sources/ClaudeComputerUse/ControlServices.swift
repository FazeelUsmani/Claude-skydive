import AppKit
@preconcurrency import ApplicationServices

@MainActor protocol TargetOwner: AnyObject {
    var localizedName: String? { get }
    var bundleIdentifier: String? { get }
    var processIdentifier: pid_t { get }
    var isTerminated: Bool { get }
    var isActive: Bool { get }
    func activateForCheck() -> Bool
}

extension NSRunningApplication: TargetOwner {
    @MainActor func activateForCheck() -> Bool {
        NSApp.yieldActivation(to: self)
        return activate(from: .current, options: [])
    }
}

/// Never pass a missing target or a wildcard to Accessibility. A prompt has no
/// synchronous approval result. Only later, prompt-free checks can report access.
@MainActor enum TargetTrust {
    static var supportsPrompt: Bool {
        #if compiler(>=6.4.4)
            if #available(macOS 27.3, *) { return true }
        #endif
        return false
    }

    static func valid(_ id: String) -> Bool {
        guard !id.isEmpty, id.utf8.count <= 255,
            id.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0)
                || (97...122).contains($0) || [45, 46].contains($0) }),
            !id.split(separator: ".", omittingEmptySubsequences: false).contains(where: \.isEmpty)
        else { return false }
        #if compiler(>=6.4.4)
            if #available(macOS 27.3, *) {
                return id != (kAXTrustedCheckTargetAllApplications as String)
            }
        #endif
        return true
    }

    #if compiler(>=6.4.4)
        @available(macOS 27.3, *)
        static func options(_ id: String, prompt: Bool) -> [String: Any]? {
            guard valid(id) else { return nil }
            var values: [String: Any] = [kAXTrustedCheckOptionTargetBundleIdentifier as String: id]
            if prompt { values[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String] = true }
            return values
        }
    #endif

    static func request(_ id: String) {
        #if compiler(>=6.4.4)
            if #available(macOS 27.3, *), let options = options(id, prompt: true) {
                _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
            }
        #endif
    }

    static func allowed(_ id: String) -> Bool {
        guard valid(id), AXIsProcessTrusted() else { return false }
        if #available(macOS 27.3, *) {
            #if compiler(>=6.4.4)
                guard let options = options(id, prompt: false) else { return false }
                return AXIsProcessTrustedWithOptions(options as CFDictionary)
            #else
                // An old SDK must not silently skip per-app enforcement on new systems.
                return false
            #endif
        }
        return true // Earlier macOS versions expose only the original global check.
    }
}

@MainActor struct ControlServices {
    let general: (Provider) -> Access
    let list: () async throws -> [Target]
    let recording: () -> Bool
    let matches: (Target) -> Bool
    let allowed: (String) -> Bool
    let request: ((String) -> Void)?
    let check: (Target, Provider, Pixel?) async throws -> Void
    let driver: (Target, Provider, String) -> any Driver
    let now: () -> ContinuousClock.Instant

    static var system: Self {
        var prompt: ((String) -> Void)?
        if TargetTrust.supportsPrompt { prompt = { TargetTrust.request($0) } }
        return Self(
            general: { Access.current(for: $0) },
            list: { try await Target.available() },
            recording: { CGPreflightScreenCaptureAccess() },
            matches: { $0.matchesCurrentWindow() }, allowed: { TargetTrust.allowed($0) },
            request: prompt,
            check: { target, provider, point in
                try await Live(target: target, provider: provider, sessionKey: "").checkTarget(pointer: point)
            },
            driver: { Live(target: $0, provider: $1, sessionKey: $2) },
            now: { .now })
    }
}

enum ConsentState: Equatable {
    case idle, awaiting, needsFocus, verified, notGranted, cancelled, timedOut, revoked, changed

    var message: String {
        switch self {
        case .idle: "Check focus if access is already allowed."
        case .awaiting: "Awaiting permission. Respond in macOS, then check the decision."
        case .needsFocus: "Access detected. Choose Check focus to verify this window."
        case .verified: "Focus checked. Each action still needs approval."
        case .notGranted: "Access not confirmed. The request may be pending, dismissed or denied."
        case .cancelled: "Stopped waiting. Dismiss any remaining macOS prompt yourself."
        case .timedOut: "Permission wait timed out. No action taken. Dismiss any remaining macOS prompt."
        case .revoked: "Access is no longer confirmed. Check permissions and verify focus again."
        case .changed: "Window or app changed. Refresh and select the window again."
        }
    }
}
