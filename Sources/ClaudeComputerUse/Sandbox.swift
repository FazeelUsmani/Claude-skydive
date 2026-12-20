import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

func png(_ image: CGImage) throws -> Data {
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
    else { throw Failure.capture }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw Failure.capture }
    return data as Data
}

/// Scripted peer and in-memory scratchpad. No URLSession, window enumeration or input events.
@MainActor final class Sandbox: Driver {
    let screen = Screen(frame: CGRect(x: 0, y: 0, width: 800, height: 480))
    private var turn = 0
    private var focused = false
    private var draft = ""
    private var saved = false

    func call(_ request: URLRequest) async throws -> Data {
        turn += 1
        func tool(_ id: String, _ input: Object) -> Object {
            ["type": "tool_use", "name": "computer", "id": id, "input": input]
        }
        let blocks: [Object]
        switch turn {
        case 1:
            blocks = [
                ["type": "text", "text": "I’ll look at the simulated list."],
                tool("first", ["action": "screenshot"]),
            ]
        case 2:
            blocks = [
                ["type": "text", "text": "I’ll add the reminder, then check the result."],
                tool("focus", ["action": "left_click", "coordinate": [155, 225]]),
                tool("text", ["action": "type", "text": "Pack for the coast"]),
                tool("save", ["action": "key", "text": "Return"]),
                tool("second", ["action": "screenshot"]),
            ]
        case 3 where saved:
            blocks = [
                [
                    "type": "text",
                    "text": "Added “Pack for the coast” to the simulated list. Nothing left this Mac.",
                ]
            ]
        default: throw Failure.invalid
        }
        return try JSONSerialization.data(
            withJSONObject: [
                "stop_reason": turn == 3 ? "end_turn" : "tool_use", "content": blocks,
            ] as Object)
    }

    func perform(_ action: Action) async throws -> Data? {
        switch action {
        case .screenshot: return try frame()
        case .click(let point, _) where (68...732).contains(point.x) && (188...260).contains(point.y):
            focused = true
        case .type(let value) where focused: draft = value
        case .key("return") where focused && !draft.isEmpty: saved = true
        default: throw Failure.input
        }
        return nil
    }

    func frame() throws -> Data {
        guard
            let c = CGContext(
                data: nil, width: 800, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Failure.capture }
        let ink = CGColor(red: 0.09, green: 0.19, blue: 0.21, alpha: 1)
        let muted = CGColor(red: 0.32, green: 0.43, blue: 0.46, alpha: 1)
        let teal = CGColor(red: 0.02, green: 0.45, blue: 0.42, alpha: 1)
        func text(_ string: String, x: CGFloat, top: CGFloat, size: CGFloat, color: CGColor, bold: Bool = false) {
            let font = CTFontCreateWithName((bold ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString, size, nil)
            let label = NSAttributedString(
                string: string,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                ])
            c.textPosition = CGPoint(x: x, y: 480 - top)
            CTLineDraw(CTLineCreateWithAttributedString(label), c)
        }
        c.setFillColor(CGColor(red: 0.92, green: 0.96, blue: 0.95, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: 800, height: 480))
        text("WEEKEND    /    CHECKLIST", x: 68, top: 80, size: 17, color: teal, bold: true)
        text("Trip to the coast", x: 66, top: 142, size: 46, color: ink, bold: true)
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.addPath(
            CGPath(
                roundedRect: CGRect(x: 68, y: 220, width: 664, height: 72), cornerWidth: 15, cornerHeight: 15,
                transform: nil))
        c.fillPath()
        text("+    Add a reminder", x: 94, top: 232, size: 24, color: muted)
        for (index, item) in (saved ? [draft, "Check train times"] : ["Check train times"]).enumerated() {
            let top = CGFloat(322 + 66 * index)
            c.setStrokeColor(teal)
            c.setLineWidth(2)
            c.strokeEllipse(in: CGRect(x: 82, y: 480 - top - 2, width: 22, height: 22))
            text(item, x: 128, top: top, size: 26, color: ink)
        }
        guard let image = c.makeImage() else { throw Failure.capture }
        return try png(image)
    }
}
