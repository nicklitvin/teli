import Foundation

/// The smooth way to fly between two spots on the map (van Wijk & Nuij, "Smooth and efficient
/// zooming and panning"): pull back just far enough to see where you're going, cross, and drop back
/// in, at a speed that looks constant. The same as `src/lib/flight.ts`.
struct FlightPath: Equatable {
    /// A view of the map: its centre and how many points one map unit takes.
    struct Stop: Equatable { var x: Double; var y: Double; var s: Double }

    /// How far a flight pulls back; higher climbs more.
    private static let rho = 1.3

    let a: Stop
    let b: Stop
    /// How far the flight feels, for deciding how long it should take.
    let length: Double
    private let width: Double
    private let distance: Double
    private let r0: Double
    private let climb: Double
    private let zoomOnly: Bool

    /// `width` is the screen's width in points.
    init(from a: Stop, to b: Stop, width: Double) {
        self.a = a
        self.b = b
        self.width = width
        let wa: Double = width / a.s
        let wb: Double = width / b.s
        let d: Double = hypot(b.x - a.x, b.y - a.y)
        distance = d
        zoomOnly = d < min(wa, wb) * 1e-3
        if zoomOnly {
            r0 = 0
            climb = log(wb / wa) / Self.rho
        } else {
            let r2: Double = Self.rho * Self.rho
            let grown: Double = wb * wb - wa * wa
            let span: Double = r2 * r2 * d * d
            let b0: Double = (grown + span) / (2 * wa * r2 * d)
            let b1: Double = (grown - span) / (2 * wb * r2 * d)
            r0 = -asinh(b0)
            climb = (asinh(b0) - asinh(b1)) / Self.rho
        }
        length = abs(climb)
    }

    /// The view `k` (0 to 1) of the way there.
    func at(_ k: Double) -> Stop {
        if k <= 0 { return a }
        if k >= 1 { return b }
        let wa: Double = width / a.s
        if zoomOnly {
            return Stop(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k, s: width / (wa * exp(Self.rho * climb * k)))
        }
        let r: Double = Self.rho * climb * k + r0
        let across: Double = cosh(r0) * tanh(r) - sinh(r0)
        let u: Double = across * wa / (Self.rho * Self.rho * distance)
        return Stop(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u, s: width * cosh(r) / (wa * cosh(r0)))
    }
}
