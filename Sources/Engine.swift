import Foundation

/// Critically damped spring scroll smoother. Pure math, no AppKit — unit-testable.
/// Wheel ticks move a target; position chases it with continuous velocity
/// (ease-in AND ease-out, no overshoot, stable for any frame time).
struct SmoothEngine {
    var smoothTime: Double = 0.16   // seconds; higher = silkier / longer glide
    var step: Double = 40           // pixels per wheel line

    private struct Axis {
        var r = 0.0    // remaining distance to target
        var v = 0.0    // velocity (px/s) toward target
        var acc = 0.0  // sub-pixel carry for integer-only consumers
    }
    private var y = Axis(), x = Axis()
    private let maxQueue = 4000.0

    var isActive: Bool { y.r != 0 || x.r != 0 || y.v != 0 || x.v != 0 }

    struct Out {
        var yInt: Int32 = 0, xInt: Int32 = 0       // whole pixels (carry-corrected)
        var yFrac: Double = 0, xFrac: Double = 0   // exact sub-pixel step
        var any: Bool { yFrac != 0 || xFrac != 0 }
    }

    /// Feed wheel ticks (in lines). Opposite direction drops queued travel but keeps
    /// momentum, so reversal brakes and turns smoothly instead of snapping.
    mutating func add(linesY: Double, linesX: Double) {
        Self.push(&y, linesY * step, maxQueue)
        Self.push(&x, linesX * step, maxQueue)
    }

    private static func push(_ a: inout Axis, _ d: Double, _ cap: Double) {
        guard d != 0 else { return }
        if a.r != 0 && (a.r < 0) != (d < 0) { a.r = d } else { a.r += d }
        a.r = max(-cap, min(cap, a.r))
    }

    mutating func frame(dt: Double) -> Out {
        let w = 2 / smoothTime
        let ax = Self.advance(&y, dt, w), bx = Self.advance(&x, dt, w)
        return Out(yInt: ax.0, xInt: bx.0, yFrac: ax.1, xFrac: bx.1)
    }

    private static func advance(_ a: inout Axis, _ dt: Double, _ w: Double) -> (Int32, Double) {
        guard a.r != 0 || a.v != 0 else { return (0, 0) }
        let h = w * dt
        let e = 1 / (1 + h + 0.48 * h * h + 0.235 * h * h * h)
        let c = -a.r
        let t = (a.v + w * c) * dt
        a.v = (a.v - w * t) * e
        var r2 = -(c + t) * e
        var moved = a.r - r2

        // Settled: flush the last bit so total travel is exact.
        if abs(r2) < 0.25 && abs(a.v) < 8 { moved += r2; r2 = 0; a.v = 0 }
        a.r = r2

        a.acc += moved
        let out = a.r == 0 ? a.acc.rounded() : a.acc.rounded()
        a.acc = a.r == 0 ? 0 : a.acc - out
        return (Int32(out), moved)
    }
}
