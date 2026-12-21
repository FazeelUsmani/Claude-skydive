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
        func color(_ hex: Int) -> CGColor {
            CGColor(
                red: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        func polygon(_ points: [(Int, Int)], _ hex: Int) {
            c.beginPath()
            for (i, p) in points.enumerated() {
                let pt = CGPoint(x: p.0, y: 480 - p.1)
                if i == 0 { c.move(to: pt) } else { c.addLine(to: pt) }
            }
            c.closePath()
            c.setFillColor(color(hex))
            c.fillPath()
        }
        func line(_ from: CGPoint, _ to: CGPoint, _ color: CGColor, width: CGFloat = 2) {
            c.setStrokeColor(color)
            c.setLineWidth(width)
            c.move(to: from)
            c.addLine(to: to)
            c.strokePath()
        }
        c.setFillColor(color(0xFCFCFF))
        c.fill(CGRect(x: 0, y: 0, width: 800, height: 480))
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: 318, width: 800, height: 162))
        let sky = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x363279), color(0x7166BD), color(0xF5AF99)] as CFArray,
            locations: [0, 0.61, 1])!
        c.drawLinearGradient(
            sky, start: CGPoint(x: 200, y: 456), end: CGPoint(x: 635, y: 345),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.setFillColor(color(0xFFE1AC))
        c.fillEllipse(in: CGRect(x: 592, y: 362, width: 79, height: 79))
        polygon(
            [
                (380, 122), (497, 73), (514, 84), (537, 77), (611, 112), (738, 70), (800, 86), (800, 164),
                (380, 164),
            ], 0x6965A2)
        polygon([(353, 114), (800, 114), (800, 166), (353, 166)], 0x999CDA)
        polygon([(595, 114), (666, 114), (702, 166), (530, 166)], 0xF3BEB2)
        for i in 0..<10 {
            let x = CGFloat(546 + (i * 37) % 94)
            let y = CGFloat(361 - 5 * i)
            line(
                CGPoint(x: x, y: y), CGPoint(x: x + CGFloat(38 + i % 3 * 19), y: y),
                color(i % 2 == 0 ? 0xFFD6AD : 0xA896C5))
        }
        polygon(
            [(0, 88), (160, 111), (291, 91), (365, 70), (421, 100), (459, 94), (553, 132), (455, 162), (0, 162)],
            0x423F89)
        polygon([(653, 136), (713, 98), (745, 93), (800, 49), (800, 166), (540, 166)], 0x38396E)
        polygon([(0, 125), (392, 135), (467, 117), (494, 126), (527, 128), (591, 162), (0, 162)], 0x2C3064)
        for (x, h) in [(727, 48), (752, 68), (769, 54), (788, 79), (473, 44), (458, 34), (442, 54)] {
            for i in 0..<3 {
                let y = (x > 700 ? 131 : 141) - h + i * h / 4
                let w = 6 + i * 4
                polygon([(x, y), (x + w, y + h / 2), (x - w, y + h / 2)], 0x282D5E)
            }
        }
        for (x, y) in [(542, 428), (561, 438), (692, 421)] {
            line(CGPoint(x: x - 6, y: y + 3), CGPoint(x: x, y: y), color(0x424278))
            line(CGPoint(x: x, y: y), CGPoint(x: x + 6, y: y + 3), color(0x424278))
        }
        c.restoreGState()
        text(
            "W E E K E N D     /     C H E C K L I S T", x: 58, top: 56, size: 14, color: color(0xE1DEFF),
            bold: true)
        text("Trip to the coast", x: 56, top: 111, size: 43, color: color(0xFFFFFF), bold: true)
        c.addPath(
            CGPath(
                roundedRect: CGRect(x: 68, y: 220, width: 664, height: 72), cornerWidth: 14, cornerHeight: 14,
                transform: nil))
        c.setFillColor(color(0xEFEEFA))
        c.setStrokeColor(color(0xDDDDF1))
        c.drawPath(using: .fillStroke)
        text("+", x: 87, top: 234, size: 32, color: color(0x5855B2))
        text("Add a reminder", x: 133, top: 233, size: 23, color: color(0x565881))
        let items = (saved ? [draft] : []) + ["Check train times", "Book a room"]
        for (index, item) in items.enumerated() {
            let y = CGFloat(480 - (306 + index * 60))
            let done = item == "Book a room"
            let circle = CGRect(x: 84, y: y - 11, width: 23, height: 23)
            c.setLineWidth(2)
            c.setStrokeColor(color(0x9498B6))
            if done {
                c.setFillColor(color(0x5152BC))
                c.fillEllipse(in: circle)
                line(CGPoint(x: 90, y: y), CGPoint(x: 94, y: y - 4), color(0xFFFFFF))
                line(CGPoint(x: 94, y: y - 4), CGPoint(x: 101, y: y + 4), color(0xFFFFFF))
            } else {
                c.strokeEllipse(in: circle)
            }
            text(item, x: 132, top: 480 - y + 8, size: 23, color: color(done ? 0x6D7085 : 0x22243B))
            if index < items.count - 1 {
                line(CGPoint(x: 132, y: y - 30), CGPoint(x: 731, y: y - 30), color(0xE6E7F2), width: 1)
            }
        }
        guard let image = c.makeImage() else { throw Failure.capture }
        return try png(image)
    }
}
