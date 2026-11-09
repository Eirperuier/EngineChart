public import CoreGraphics

/// The shape a mark is clipped to (`clipShape(_:)`), in its own frame, as Swift Charts clips each mark (iOS
/// 27, measured: a bar 30 points wide clipped to a `Circle()` is a circle 30 across in its middle).
public enum MarkClip: Sendable, Equatable {
    case rectangle(cornerRadius: Double)
    case circle
    case ellipse
    case capsule
    /// `UnevenRoundedRectangle`: each corner its own radius, a bar's top two rounded as Health rounds them.
    case corners(topLeading: Double, bottomLeading: Double, bottomTrailing: Double, topTrailing: Double)

    /// The shape in `rect`.
    public func path(in rect: CGRect) -> CGPath {
        switch self {
        case .rectangle(let radius):
            let corner = min(radius, rect.width / 2, rect.height / 2)
            return CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
        case .circle:
            let side = min(rect.width, rect.height)
            return CGPath(ellipseIn: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side), transform: nil)
        case .ellipse:
            return CGPath(ellipseIn: rect, transform: nil)
        case .capsule:
            let corner = min(rect.width, rect.height) / 2
            return CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
        case .corners(let topLeading, let bottomLeading, let bottomTrailing, let topTrailing):
            // None more than half the shorter side, as a rounded rectangle's.
            let most = min(rect.width, rect.height) / 2
            let (tl, bl, br, tr) = (
                min(max(topLeading, 0), most), min(max(bottomLeading, 0), most),
                min(max(bottomTrailing, 0), most), min(max(topTrailing, 0), most)
            )
            let path = CGMutablePath()
            path.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
            path.addArc(
                tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
                tangent2End: CGPoint(x: rect.maxX, y: rect.minY + tr),
                radius: tr
            )
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
            path.addArc(
                tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                tangent2End: CGPoint(x: rect.maxX - br, y: rect.maxY),
                radius: br
            )
            path.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
            path.addArc(
                tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                tangent2End: CGPoint(x: rect.minX, y: rect.maxY - bl),
                radius: bl
            )
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
            path.addArc(
                tangent1End: CGPoint(x: rect.minX, y: rect.minY),
                tangent2End: CGPoint(x: rect.minX + tl, y: rect.minY),
                radius: tl
            )
            path.closeSubpath()
            return path
        }
    }
}

/// How far `offset(xStart:xEnd:yStart:yEnd:)` moves a mark's edges, in points on screen: its left, right,
/// top and bottom (Swift Charts' start is the top, iOS 27, measured).
public struct MarkEdges: Sendable, Equatable {
    public var left = 0.0
    public var right = 0.0
    public var top = 0.0
    public var bottom = 0.0

    public init(left: Double = 0, right: Double = 0, top: Double = 0, bottom: Double = 0) {
        (self.left, self.right, self.top, self.bottom) = (left, right, top, bottom)
    }

    /// `rect` with its edges moved.
    public func apply(to rect: CGRect) -> CGRect {
        CGRect(x: rect.minX + left, y: rect.minY + top, width: rect.width - left + right, height: rect.height - top + bottom)
    }
}
