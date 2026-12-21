import SwiftUI
import Testing

@testable import ClaudeComputerUse

/// Opt in with scripts/claude-computer-use benchmark. No threshold depends on the machine.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["CLAUDE_COMPUTER_USE_BENCHMARK"] == "1"))
struct BenchmarkTests {
    func report(_ label: String, _ samples: [Double]) {
        let ordered = samples.sorted()
        func percentile(_ fraction: Double) -> Double {
            ordered[Int(ceil(fraction * Double(ordered.count))) - 1]
        }
        print(
            String(
                format: "BENCH %@ n=%d p50=%.3f ms p95=%.3f ms", label, ordered.count, percentile(0.50),
                percentile(0.95)))
    }

    func ms(_ started: ContinuousClock.Instant) -> Double {
        let time = started.duration(to: .now).components
        return Double(time.seconds) * 1000 + Double(time.attoseconds) / 1e15
    }

    @Test func offlineTimings() async throws {
        _ = NSApplication.shared
        let model = Console(openDemo: true)
        let run = try #require(model.session)
        for _ in 0..<3 { await run.approve(run.ticket)?.value }
        let host = NSHostingView(rootView: Workspace(model: model))
        let frame = CGRect(x: 0, y: 0, width: 1020, height: 724)
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: frame))
        print("BENCH bitmap \(bitmap.pixelsWide) × \(bitmap.pixelsHigh)")
        var raster = [Double]()
        var control = [Double]()
        var demo = [Double]()
        var checks = [Double]()
        let input: Object = ["action": "left_click", "coordinate": [155, 225]]
        for i in -3..<30 {
            let t0 = ContinuousClock.now
            host.cacheDisplay(in: frame, to: bitmap)
            let drawDuration = ms(t0)
            let t1 = ContinuousClock.now
            for _ in 0..<1000 { _ = try Action.parse(input, screen: run.screen) }
            let validationDuration = ms(t1)
            let controlSession = Session(task: Console.sample, driver: Sandbox())
            let t2 = ContinuousClock.now
            controlSession.pause()
            controlSession.resume()
            let pauseDuration = ms(t2)
            let t3 = ContinuousClock.now
            let session = Session(task: Console.sample, driver: Sandbox())
            for _ in 0..<8 { await session.approve(session.ticket)?.value }
            let demoDuration = ms(t3)
            try #require(session.phase == .done && session.screenshots == 2)
            if i >= 0 {
                raster.append(drawDuration)
                checks.append(validationDuration)
                control.append(pauseDuration)
                demo.append(demoDuration)
            }
        }
        report("review bitmap redraw", raster)
        report("1000 pointer validations", checks)
        report("pause + resume state changes", control)
        report("complete eight-step sandbox", demo)
    }
}
