public import CoreGraphics
import Foundation

/// `SectorMark`s as Swift Charts lays them out (iOS 27, measured; docs/chart-engine.md §9.5): each a share
/// of the turn by its angle value, from twelve o'clock clockwise in the order written, between an inner
/// and an outer radius, kept `angularInset` points from the next, its corners rounded.
public enum Sectors {
    /// How big a radius is, as `MarkDimension` says it for a sector.
    public enum Radius: Sendable, Equatable {
        case automatic
        case fixed(Double)
        /// Of what it's measured against: the room there is for the outer radius, the outer radius for
        /// the inner.
        case ratio(Double)
        /// What it's measured against, less this.
        case inset(Double)

        func points(of whole: Double, automatic: Double) -> Double {
            switch self {
            case .automatic: automatic
            case .fixed(let points): points
            case .ratio(let ratio): whole * ratio
            case .inset(let inset): whole - inset
            }
        }
    }

    /// One sector's angles, clockwise from twelve o'clock in radians, as `CGContext` turns them on a
    /// screen (y down).
    public struct Slice: Sendable, Equatable {
        public var start: Double
        public var end: Double
    }

    /// The slices of the whole turn the values take, in order; none for values that add to nothing.
    /// Negative values take no share.
    public static func slices(_ values: [Double]) -> [Slice] {
        let total = values.reduce(0) { $0 + max($1, 0) }
        guard total > 0 else { return values.map { _ in Slice(start: -.pi / 2, end: -.pi / 2) } }
        var at = -Double.pi / 2
        return values.map { value in
            let turn = max(value, 0) / total * 2 * .pi
            defer { at += turn }
            return Slice(start: at, end: at + turn)
        }
    }

    /// The outer and inner radius of a sector with `room` points of radius to fill.
    public static func radii(outer: Radius, inner: Radius, room: Double) -> (outer: Double, inner: Double) {
        let outside = max(outer.points(of: room, automatic: room), 0)
        let inside = min(max(inner.points(of: outside, automatic: 0), 0), outside)
        return (outside, inside)
    }

    /// A sector's shape around `center`: between `inner` and `outer`, each side `inset / 2` points in
    /// from its slice's edge, every corner rounded `cornerRadius`. A slice of the whole turn is a ring.
    public static func path(
        _ slice: Slice, center: CGPoint, outer: Double, inner: Double, inset: Double = 0, cornerRadius: Double = 0
    ) -> CGPath {
        let path = CGMutablePath()
        let sweep = slice.end - slice.start
        guard sweep > 0, outer > inner else { return path }
        func point(_ angle: Double, _ radius: Double) -> CGPoint {
            CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }
        // The whole turn: a disc, or a ring, without edges to keep apart or round.
        if sweep >= 2 * .pi - 1e-9 {
            path.addEllipse(in: CGRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2))
            if inner > 0 {
                path.addEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2))
            }
            return path
        }
        let half = inset / 2
        // Where the sides, `half` in from the slice's edges, meet: the apex of a pie's slice.
        let apex = half > 0 ? half / sin(min(sweep / 2, .pi / 2)) : 0
        let innermost = max(inner, apex)
        guard outer > innermost else { return path }
        // Corners no rounder than the sector's depth and its narrowest width allow.
        let corner = max(min(cornerRadius, (outer - innermost) / 2, outer * sin(sweep / 2) - half), 0)

        // A corner where a side meets a circle of `radius`, on the side at `edge` (+1 the end's, -1 the
        // start's), `outward` for the outer circle: where it leaves the side, the fillet's center, and
        // where it meets the circle.
        func fillet(edge: Double, radius: Double, outward: Bool) -> (side: CGPoint, center: CGPoint, circle: CGPoint) {
            let angle = edge > 0 ? slice.end : slice.start
            let reach = outward ? radius - corner : radius + corner
            let off = asin(min((half + corner) / max(reach, 1e-9), 1))
            let middle = angle - edge * off
            let along = (reach * reach - (half + corner) * (half + corner)).squareRoot()
            let normal = angle - edge * .pi / 2
            let side = CGPoint(
                x: center.x + cos(angle) * along + cos(normal) * half, y: center.y + sin(angle) * along + sin(normal) * half
            )
            return (side, point(middle, reach), point(middle, radius))
        }
        func circleAngle(_ p: CGPoint) -> Double { atan2(p.y - center.y, p.x - center.x) }

        // A corner's arc, from one point on its fillet to the other the short way round.
        func round(_ center: CGPoint, from: CGPoint, to: CGPoint) {
            guard corner > 0 else { return path.addLine(to: to) }
            let a = atan2(from.y - center.y, from.x - center.x)
            var b = atan2(to.y - center.y, to.x - center.x)
            while b - a > .pi { b -= 2 * .pi }
            while b - a < -.pi { b += 2 * .pi }
            path.addArc(center: center, radius: corner, startAngle: a, endAngle: b, clockwise: b < a)
        }

        let outStart = fillet(edge: -1, radius: outer, outward: true)
        let outEnd = fillet(edge: 1, radius: outer, outward: true)
        path.move(to: outStart.side)
        round(outStart.center, from: outStart.side, to: outStart.circle)
        path.addArc(center: center, radius: outer, startAngle: circleAngle(outStart.circle), endAngle: circleAngle(outEnd.circle), clockwise: false)
        round(outEnd.center, from: outEnd.circle, to: outEnd.side)
        if inner > apex {
            let inEnd = fillet(edge: 1, radius: inner, outward: false)
            let inStart = fillet(edge: -1, radius: inner, outward: false)
            path.addLine(to: inEnd.side)
            round(inEnd.center, from: inEnd.side, to: inEnd.circle)
            path.addArc(center: center, radius: inner, startAngle: circleAngle(inEnd.circle), endAngle: circleAngle(inStart.circle), clockwise: true)
            round(inStart.center, from: inStart.circle, to: inStart.side)
        } else {
            // A pie's slice comes to its apex, its sides kept apart there.
            path.addLine(to: point((slice.start + slice.end) / 2, apex))
        }
        path.closeSubpath()
        return path
    }
}
