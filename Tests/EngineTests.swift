import Foundation

// plain-Swift checks for the smoothing engine; exits non-zero on failure
@main
struct EngineTests {
    static var failures = 0

    static func expect(_ ok: Bool, _ name: String) {
        print(ok ? "pass  \(name)" : "FAIL  \(name)")
        if !ok { failures += 1 }
    }

    /// Runs the engine frame by frame. `ticks` are (frame, lines) wheel events.
    static func run(_ ticks: [(Int, Double)], smoothTime: Double = 0.16, hz: Double = 120)
        -> (sum: Double, ints: Int32, steps: [Double]) {
        var e = SmoothEngine()
        e.smoothTime = smoothTime
        var sum = 0.0, ints: Int32 = 0, steps: [Double] = [], f = 0
        let last = ticks.map { $0.0 }.max() ?? 0
        while f < 5000 {
            for (t, l) in ticks where t == f { e.add(linesY: l, linesX: 0) }
            let o = e.frame(dt: 1 / hz)
            sum += o.yFrac; ints += o.yInt; steps.append(o.yFrac); f += 1
            if f > last && !e.isActive { break }
        }
        return (sum, ints, steps)
    }

    static func main() {
        let one = run([(0, 3)])
        expect(abs(one.sum - 120) < 0.01, "three wheel lines travel exactly 120 px")
        expect(abs(Double(one.ints) - 120) <= 1, "whole-pixel output carries the remainder")
        expect(one.steps[0] < one.steps[3], "glide eases in from rest")
        expect(one.steps.allSatisfy { $0 >= 0 }, "never overshoots or runs backwards")
        let peak = one.steps.max()!
        let jerk = zip(one.steps.dropFirst(), one.steps).map { abs($0 - $1) }.max()!
        expect(jerk < peak * 0.35, "speed changes gradually between frames")

        let burst = run((0..<10).map { ($0 * 7, 1.0) }, hz: 60)
        expect(abs(burst.sum - 400) < 0.01, "a burst of ticks at 60 Hz sums exactly")

        let flip = run([(0, 5), (10, -1)])
        expect(flip.sum < 200 && flip.sum > -40, "reversing drops queued travel and turns around")

        let slow = run([(0, 3)], smoothTime: 0.26), fast = run([(0, 3)], smoothTime: 0.10)
        expect(slow.steps.count > fast.steps.count, "higher smoothTime glides longer")

        let capped = run([(0, 100_000)], hz: 60)
        expect(abs(capped.sum - 4000) < 0.01, "queued travel is capped at 4000 px")

        exit(failures == 0 ? 0 : 1)
    }
}
