public import CoreGraphics
import Foundation

/// How a line goes from point to point, Swift Charts' `InterpolationMethod`, worked as D3's curves are
/// (Swift Charts' read the same: catmullRom centripetal, monotone keeping each run's direction).
public enum Curve: Sendable, Equatable {
    case linear
    /// Centripetal at `alpha` 0.5 unless set.
    case catmullRom(alpha: Double)
    /// Through every point, never over- or undershooting between two (Steffen's, D3's monotoneX).
    case monotone
    case cardinal(tension: Double)
    /// Stepping at a point's start, half-way, or its end.
    case stepStart, stepCenter, stepEnd

    /// The same line drawn the other way, as an area's base goes back along it.
    public var reversed: Curve {
        switch self {
        case .stepStart: .stepEnd
        case .stepEnd: .stepStart
        default: self
        }
    }

    /// The line through `points`, in order, added to `path`: moving to the first, or on to it from
    /// where the path is.
    public func add(_ points: [CGPoint], to path: CGMutablePath, continuing: Bool = false) {
        guard let first = points.first else { return }
        if continuing { path.addLine(to: first) } else { path.move(to: first) }
        guard points.count > 1 else { return }
        switch self {
        case .linear:
            points.dropFirst().forEach { path.addLine(to: $0) }
        case .stepStart, .stepCenter, .stepEnd:
            let at: Double = self == .stepStart ? 0 : self == .stepCenter ? 0.5 : 1
            for (from, to) in zip(points, points.dropFirst()) {
                let x = from.x + (to.x - from.x) * at
                path.addLine(to: CGPoint(x: x, y: from.y))
                path.addLine(to: CGPoint(x: x, y: to.y))
                path.addLine(to: to)
            }
        case .catmullRom(let alpha):
            Self.catmullRom(points, alpha: alpha, path)
        case .cardinal(let tension):
            let k = (1 - tension) / 6
            for index in 0..<points.count - 1 {
                let (p1, p2) = (points[index], points[index + 1])
                let p0 = index > 0 ? points[index - 1] : p1
                let p3 = index + 2 < points.count ? points[index + 2] : p2
                path.addCurve(
                    to: p2, control1: CGPoint(x: p1.x + k * (p2.x - p0.x), y: p1.y + k * (p2.y - p0.y)),
                    control2: CGPoint(x: p2.x + k * (p1.x - p3.x), y: p2.y + k * (p1.y - p3.y))
                )
            }
        case .monotone:
            Self.monotone(points, path)
        }
    }

    private static func catmullRom(_ points: [CGPoint], alpha: Double, _ path: CGMutablePath) {
        func length(_ a: CGPoint, _ b: CGPoint) -> Double { pow(hypot(b.x - a.x, b.y - a.y), alpha) }
        for index in 0..<points.count - 1 {
            let (p1, p2) = (points[index], points[index + 1])
            let l01 = index > 0 ? length(points[index - 1], p1) : 0
            let l12 = length(p1, p2)
            let l23 = index + 2 < points.count ? length(p2, points[index + 2]) : 0
            var c1 = p1
            var c2 = p2
            if l01 > 1e-12 {
                let p0 = points[index - 1]
                let a = 2 * l01 * l01 + 3 * l01 * l12 + l12 * l12
                let n = 3 * l01 * (l01 + l12)
                c1 = CGPoint(x: (p1.x * a - p0.x * l12 * l12 + p2.x * l01 * l01) / n, y: (p1.y * a - p0.y * l12 * l12 + p2.y * l01 * l01) / n)
            }
            if l23 > 1e-12 {
                let p3 = points[index + 2]
                let b = 2 * l23 * l23 + 3 * l23 * l12 + l12 * l12
                let m = 3 * l23 * (l23 + l12)
                c2 = CGPoint(x: (p2.x * b + p1.x * l23 * l23 - p3.x * l12 * l12) / m, y: (p2.y * b + p1.y * l23 * l23 - p3.y * l12 * l12) / m)
            }
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
    }

    private static func monotone(_ points: [CGPoint], _ path: CGMutablePath) {
        let count = points.count
        guard count > 2 else { return path.addLine(to: points[1]) }
        func slope(_ i: Int) -> Double {
            let h = points[i + 1].x - points[i].x
            return h == 0 ? 0 : (points[i + 1].y - points[i].y) / h
        }
        var tangents = [Double](repeating: 0, count: count)
        for i in 1..<count - 1 {
            let (h0, h1) = (points[i].x - points[i - 1].x, points[i + 1].x - points[i].x)
            let (s0, s1) = (slope(i - 1), slope(i))
            let p = h0 + h1 == 0 ? 0 : (s0 * h1 + s1 * h0) / (h0 + h1)
            let sign = (s0 > 0 ? 1.0 : s0 < 0 ? -1 : 0) + (s1 > 0 ? 1.0 : s1 < 0 ? -1 : 0)
            tangents[i] = sign * min(abs(s0), abs(s1), 0.5 * abs(p))
        }
        // The ends lean as the one segment there does, past the tangent beside them.
        func end(_ i: Int, _ j: Int, _ neighbour: Double) -> Double {
            let h = points[j].x - points[i].x
            return h == 0 ? neighbour : (3 * (points[j].y - points[i].y) / h - neighbour) / 2
        }
        tangents[0] = end(0, 1, tangents[1])
        tangents[count - 1] = end(count - 2, count - 1, tangents[count - 2])
        for i in 0..<count - 1 {
            let (a, b) = (points[i], points[i + 1])
            let dx = (b.x - a.x) / 3
            path.addCurve(
                to: b, control1: CGPoint(x: a.x + dx, y: a.y + dx * tangents[i]),
                control2: CGPoint(x: b.x - dx, y: b.y - dx * tangents[i + 1])
            )
        }
    }
}
