public import CoreGraphics
import Foundation

/// A point's shape, Swift Charts' `BasicChartSymbolShape`, drawn as it draws them (iOS 27, measured at the
/// default size, 8 points across for a circle): shapes with corners rounded a point, the crossed ones
/// of round-ended strokes. `symbol(by:)` gives each value the next shape in `order`.
public enum PointSymbol: String, Sendable, Equatable, CaseIterable {
    case circle, square, triangle, diamond, pentagon, plus, cross, asterisk

    /// The shapes `symbol(by:)` gives the values in turn, as Swift Charts' legend lists them: seven, the pentagon
    /// none's (iOS 27 and macOS 27, measured with ten values).
    public static let order: [PointSymbol] = [.circle, .cross, .triangle, .plus, .square, .asterisk, .diamond]

    /// The shape around `center`, sized as a circle of `radius` is (4 by default): added to `path`, each
    /// part going round the same way so overlapping ones fill as one.
    public func add(to path: CGMutablePath, at center: CGPoint, radius: Double) {
        let k = radius / 4
        // Measured across at the default size: square 7.3, triangle 8.7 by 7.7, diamond 8.7, pentagon 8.3
        // by 8, plus 9 with arms 2.8 thick and near square ends, cross 7.7, asterisk 8.7 by 9.3 with arms 2.
        switch self {
        case .circle:
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        case .square:
            Self.rounded(Self.polygon(center, 2.67 * k * 2.squareRoot(), corners: 4, turn: 45), 1 * k, path)
        case .triangle:
            let circumradius = 6.67 * k / 3.squareRoot()
            // Its box, not its centroid, on the point.
            let middle = CGPoint(x: center.x, y: center.y + circumradius / 4)
            Self.rounded(Self.polygon(middle, circumradius, corners: 3, turn: 0), 1 * k, path)
        case .diamond:
            Self.rounded(Self.polygon(center, 3.33 * k, corners: 4, turn: 0), 1 * k, path)
        case .pentagon:
            let circumradius = 3.33 * k
            let middle = CGPoint(x: center.x, y: center.y + circumradius * 0.095)
            Self.rounded(Self.polygon(middle, circumradius, corners: 5, turn: 0), 1 * k, path)
        case .plus:
            Self.strokes(center, length: 3.08 * k, width: 2.83 * k, corner: 0.67 * k, angles: [0, 90], path)
        case .cross:
            Self.strokes(center, length: 3.54 * k, width: 2.67 * k, angles: [45, 135], path)
        case .asterisk:
            Self.strokes(center, length: 3.67 * k, width: 2 * k, angles: [90, 30, 150], path)
        }
    }

    /// A regular polygon's corners, the first `turn` degrees clockwise from straight up.
    private static func polygon(_ center: CGPoint, _ circumradius: Double, corners: Int, turn: Double) -> [CGPoint] {
        (0..<corners).map { index in
            let angle = (-90 + turn + Double(index) * 360 / Double(corners)) * .pi / 180
            return CGPoint(x: center.x + cos(angle) * circumradius, y: center.y + sin(angle) * circumradius)
        }
    }

    /// The polygon grown `by` all round, its corners round: an arc about each corner from one side's
    /// outward normal to the next's.
    private static func rounded(_ corners: [CGPoint], _ by: Double, _ path: CGMutablePath) {
        let count = corners.count
        for index in 0..<count {
            let (previous, corner, next) = (corners[(index + count - 1) % count], corners[index], corners[(index + 1) % count])
            // Clockwise on screen, a side's outward normal is its direction turned a quarter back.
            let from = atan2(corner.y - previous.y, corner.x - previous.x) - .pi / 2
            var to = atan2(next.y - corner.y, next.x - corner.x) - .pi / 2
            while to < from { to += 2 * .pi }
            let start = CGPoint(x: corner.x + cos(from) * by, y: corner.y + sin(from) * by)
            if index == 0 { path.move(to: start) } else { path.addLine(to: start) }
            path.addArc(center: corner, radius: by, startAngle: from, endAngle: to, clockwise: false)
        }
        path.closeSubpath()
    }

    /// Strokes through the center, `length` out to each end's middle, at each angle: round-ended, else
    /// their ends' corners `corner` round.
    private static func strokes(
        _ center: CGPoint, length: Double, width: Double, corner: Double? = nil, angles: [Double], _ path: CGMutablePath
    ) {
        let round = min(corner ?? width / 2, width / 2)
        for degrees in angles {
            let rotation = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: degrees * .pi / 180)
            let capsule = CGRect(x: -length - width / 2, y: -width / 2, width: 2 * length + width, height: width)
            path.addPath(CGPath(roundedRect: capsule, cornerWidth: round, cornerHeight: round, transform: nil), transform: rotation)
        }
    }
}
