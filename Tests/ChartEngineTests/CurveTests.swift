import CoreGraphics
import Testing

@testable import ChartEngine

@Suite struct CurveTests {
    let points = [CGPoint(x: 0, y: 30), CGPoint(x: 10, y: 80), CGPoint(x: 20, y: 40), CGPoint(x: 30, y: 90)]

    /// Monotone never goes past its points between them; Catmull-Rom does, and both go through all.
    @Test func bounds() {
        let monotone = CGMutablePath()
        Curve.monotone.add(points, to: monotone)
        #expect(monotone.boundingBoxOfPath.minY >= 30 - 1e-9 && monotone.boundingBoxOfPath.maxY <= 90 + 1e-9)
        let catmullRom = CGMutablePath()
        Curve.catmullRom(alpha: 0.5).add(points, to: catmullRom)
        #expect(catmullRom.boundingBoxOfPath.maxY > 80)
        #expect(catmullRom.currentPoint == points.last)
    }

    /// A step at the start goes up at its first point; at the end, at the next.
    @Test func steps() {
        func corners(_ curve: Curve) -> [CGPoint] {
            let path = CGMutablePath()
            curve.add(Array(points.prefix(2)), to: path)
            var found: [CGPoint] = []
            path.applyWithBlock { found.append($0.pointee.points[0]) }
            return found
        }
        #expect(corners(.stepStart) == [CGPoint(x: 0, y: 30), CGPoint(x: 0, y: 30), CGPoint(x: 0, y: 80), CGPoint(x: 10, y: 80)])
        #expect(corners(.stepEnd) == [CGPoint(x: 0, y: 30), CGPoint(x: 10, y: 30), CGPoint(x: 10, y: 80), CGPoint(x: 10, y: 80)])
        #expect(Curve.stepStart.reversed == .stepEnd)
    }
}
