import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import ClaudeComputerUse

@MainActor struct SandboxTests {
    @Test func requestSummaryDistinguishesOneSimulatedReplyFromTheLiveBudget() {
        #expect(Sidebar.requestSummary(0, live: false) == "0 simulated requests")
        #expect(Sidebar.requestSummary(1, live: false) == "1 simulated request")
        #expect(Sidebar.requestSummary(2, live: false) == "2 simulated requests")
        #expect(Sidebar.requestSummary(3, live: false) == "3 simulated requests")
        #expect(Sidebar.requestSummary(1, live: true) == "1 of 10 requests")
        #expect(Sidebar.requestSummary(10, live: true) == "10 of 10 requests")
    }

    @Test func demoCreatesTwoDistinctSyntheticFramesAndCompletes() async throws {
        let s = Session(task: "Demo", driver: Sandbox())
        await s.approve(s.ticket)?.value
        await s.approve(s.ticket)?.value
        let initial = try #require(s.image)
        let source = try #require(CGImageSourceCreateWithData(initial as CFData, nil))
        let frame = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(frame.width == 800)
        #expect(frame.height == 480)
        await s.approve(s.ticket)?.value
        #expect(s.action == .click(Pixel(x: 155, y: 225), count: 1))
        await s.approve(s.ticket)?.value
        #expect(s.action == .type("Pack for the coast"))
        await s.approve(s.ticket)?.value
        #expect(s.action == .key("return"))
        await s.approve(s.ticket)?.value
        #expect(s.action == .screenshot)
        await s.approve(s.ticket)?.value
        let final = try #require(s.image)
        #expect(initial != final)
        await s.approve(s.ticket)?.value
        #expect(s.phase == .done)
        #expect(s.image == final)
        #expect(s.turns == 3)
    }

    @Test func rejectsWrongWindowMovedTargetAndOcclusion() {
        let frame = CGRect(x: 0, y: 0, width: 500, height: 300)
        let guardrail = WindowGuard(id: 4, pid: 7, frame: frame)
        func allowed(
            _ id: UInt32 = 4, pid: Int32 = 7, moved: Bool = false, visible: Bool = true,
            front: Int32 = 7, focused: Bool = true, hit: UInt32? = 4
        ) -> Bool {
            guardrail.permits(
                id: id, pid: pid, frame: moved ? frame.offsetBy(dx: 5, dy: 0) : frame,
                onScreen: visible, frontPID: front, focused: focused ? frame : nil, hitID: hit)
        }
        #expect(allowed())
        #expect(!allowed(5))
        #expect(!allowed(pid: 9))
        #expect(!allowed(moved: true))
        #expect(!allowed(visible: false))
        #expect(!allowed(front: 9))
        #expect(!allowed(focused: false))
        #expect(!allowed(hit: 8))
        #expect(!allowed(hit: nil))
    }
}
