import CoreGraphics
import Foundation
import Testing

@testable import ClaudeComputerUse

struct ActionTests {
    let screen = Screen(frame: CGRect(x: -450, y: 30, width: 2400, height: 1600))

    @Test func imageCoordinatesMapBackToWindowPoints() {
        #expect(screen.width == 1200)
        #expect(screen.height == 800)
        #expect(screen.location(Pixel(x: 600, y: 400)) == CGPoint(x: 750, y: 830))
        #expect(Screen(frame: CGRect(x: 0, y: 0, width: 300, height: 600)).height == 600)
    }

    @Test func exactActions() throws {
        let p = Pixel(x: 1199, y: 0)
        for (name, expected) in [
            ("mouse_move", Action.move(p)), ("left_click", .click(p, count: 1)),
            ("double_click", .click(p, count: 2)),
        ] {
            #expect(try Action.parse(["action": name, "coordinate": [1199, 0]], screen: screen) == expected)
        }
        #expect(
            try Action.parse(
                [
                    "action": "scroll", "coordinate": [1199, 0], "scroll_amount": 3,
                    "scroll_direction": "down",
                ], screen: screen) == .scroll(p, -3))
        #expect(try Action.parse(["action": "screenshot"], screen: screen) == .screenshot)
        #expect(try Action.parse(["action": "key", "text": "Return"], screen: screen) == .key("return"))
        #expect(try Action.parse(["action": "type", "text": "Café"], screen: screen) == .type("Café"))
    }

    @Test func malformedOrUnsafeInputsCannotReachExecutor() {
        let invalid: [Object] = [
            ["action": "bash"], ["action": "left_click"], ["action": "screenshot", "text": "surprise"],
            ["action": "type", "text": "hello\n"], ["action": "type", "text": "a\u{202e}b"],
            ["action": "type", "text": String(repeating: "a", count: 201)], ["action": "key", "text": "cmd+q"],
            ["action": "scroll", "coordinate": [0, 0], "scroll_amount": 16, "scroll_direction": "down"],
            ["action": "key", "text": "return", "repeat": 99], ["action": "left_mouse_down"],
        ]
        for input in invalid {
            #expect(throws: Failure.self) { try Action.parse(input, screen: screen) }
        }
        for xy: [Any] in [[-1, 0], [0, 800], [1200, 1], [2, 3, 4], [true, 0], [0, 0.2], ["1", 0], [0]] {
            #expect(throws: Failure.self) {
                try Action.parse(["action": "left_click", "coordinate": xy], screen: screen)
            }
        }
    }
}
