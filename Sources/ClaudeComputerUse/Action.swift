import CoreGraphics
import Foundation

typealias Object = [String: Any]

enum Failure: Error, Equatable {
    case invalid, limit, window, access, credential, transport
    case api(Int)
    case input, capture, cli, plan
    case targetAccess, foreground, focusedFrame, obscured, focusUnavailable, pointerUnavailable
    var message: String {
        switch self {
        case .invalid: "Unsupported or malformed Claude response. No further actions allowed."
        case .limit: "Session limit reached. Start a new task to continue."
        case .window: "The selected window moved, resized or closed. Refresh the list and select it again."
        case .targetAccess:
            "Control access is missing for this specific app. Check its entry in Privacy & Security."
        case .foreground: "The target app did not take focus. Bring the window forward and check again."
        case .focusedFrame: "The focused window bounds differ from the selected window. Select it again."
        case .obscured: "The selected window is not the confirmed input destination. Check for covering windows."
        case .pointerUnavailable:
            "macOS could not verify the target or pointer location. Check the display and reselect the window."
        case .focusUnavailable:
            "macOS could not verify the focused window or field. Check target access and focus."
        case .access: "Check Screen Recording and Accessibility in System Settings."
        case .credential: "Check your API key in Permissions & setup."
        case .cli:
            "Claude Code failed or timed out. Check your CLI version, sign-in and plan limits. No API retry."
        case .plan:
            "Claude Code could not confirm a Claude subscription. Check your sign-in with claude auth status."
        case .transport: "Request failed. Check your connection and API access."
        case .api(let code): "Anthropic returned HTTP \(code). Check access, model and usage limits."
        case .input: "Input blocked. Check the focused field, window and modifier keys."
        case .capture: "Could not capture this window."
        }
    }
}

struct Screen {
    let frame: CGRect
    private var scale: CGFloat { min(1, 1200 / frame.width, 800 / frame.height) }
    var width: Int { max(1, Int(frame.width * scale)) }
    var height: Int { max(1, Int(frame.height * scale)) }

    func contains(_ pixel: Pixel) -> Bool {
        (0..<width).contains(pixel.x) && (0..<height).contains(pixel.y)
    }

    func checkedPixel(x: String, y: String) -> Pixel? {
        guard let x = Int(x), let y = Int(y) else { return nil }
        let point = Pixel(x: x, y: y)
        return contains(point) ? point : nil
    }

    func location(_ point: Pixel) -> CGPoint {
        CGPoint(
            x: frame.minX + CGFloat(point.x) * frame.width / CGFloat(width),
            y: frame.minY + CGFloat(point.y) * frame.height / CGFloat(height))
    }
}

struct Pixel: Equatable {
    let x: Int
    let y: Int
}

enum Action: Equatable {
    case screenshot
    case move(Pixel)
    case click(Pixel, count: Int)
    case type(String)
    case key(String)
    case scroll(Pixel, Int)

    static let keyCodes: [String: UInt16] = [
        "return": 36, "tab": 48, "space": 49, "backspace": 51, "escape": 53,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    var point: Pixel? {
        switch self {
        case .click(let p, _), .move(let p), .scroll(let p, _): p
        default: nil
        }
    }

    var label: String {
        let at = point.map { " at (\($0.x), \($0.y))" } ?? ""
        switch self {
        case .screenshot: return "Capture window"
        case .move: return "Move pointer" + at
        case .click(_, let count): return (count == 2 ? "Double-click" : "Click") + at
        case .scroll(_, let lines): return "Scroll \(abs(lines)) lines \(lines < 0 ? "down" : "up")" + at
        case .type(let text): return "Type \(text.count) characters"
        case .key(let key): return "Press " + key.capitalized
        }
    }

    static func parse(_ input: Object, screen: Screen) throws -> Action {
        // NSNumber also bridges JSON booleans to integers.
        func integer(_ raw: Any?) throws -> Int {
            guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                let value = n as? Int
            else { throw Failure.invalid }
            return value
        }
        func pixel() throws -> Pixel {
            guard let xy = input["coordinate"] as? [Any], xy.count == 2 else { throw Failure.invalid }
            let p = try Pixel(x: integer(xy[0]), y: integer(xy[1]))
            guard screen.contains(p) else { throw Failure.invalid }
            return p
        }
        switch (input["action"] as? String, input.count) {
        case ("screenshot", 1): return .screenshot
        case ("mouse_move", 2): return try .move(pixel())
        case ("left_click", 2): return try .click(pixel(), count: 1)
        case ("double_click", 2): return try .click(pixel(), count: 2)
        case ("scroll", 4):
            let lines = try integer(input["scroll_amount"])
            guard (1...15).contains(lines), let direction = input["scroll_direction"] as? String,
                ["up", "down"].contains(direction)
            else { throw Failure.invalid }
            return try .scroll(pixel(), direction == "up" ? lines : -lines)
        case ("type", 2):
            guard let text = input["text"] as? String, (1...200).contains(text.utf16.count),
                text.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.union(.newlines).contains($0) })
            else { throw Failure.invalid }
            return .type(text)
        case ("key", 2):
            guard let key = (input["text"] as? String)?.lowercased(), keyCodes[key] != nil
            else { throw Failure.invalid }
            return .key(key)
        default: throw Failure.invalid
        }
    }
}
