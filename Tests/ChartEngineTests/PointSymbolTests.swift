import CoreGraphics
import Testing

@testable import ChartEngine

@Suite struct PointSymbolTests {
    /// Each shape as big as Swift Charts draws it at the default size (iOS 27, measured), to a third of
    /// a point.
    @Test func shapesAreSwiftChartsSize() {
        let sizes: [(PointSymbol, Double, Double)] = [
            (.circle, 8, 8), (.square, 7.33, 7.33), (.triangle, 8.67, 7.67), (.diamond, 8.67, 8.67),
            (.pentagon, 8.33, 8), (.plus, 9, 9), (.cross, 7.67, 7.67), (.asterisk, 8.4, 9.33),
        ]
        for (symbol, width, height) in sizes {
            let path = CGMutablePath()
            symbol.add(to: path, at: CGPoint(x: 50, y: 50), radius: 4)
            let box = path.boundingBoxOfPath
            #expect(abs(box.width - width) < 0.34, "\(symbol) width \(box.width)")
            #expect(abs(box.height - height) < 0.34, "\(symbol) height \(box.height)")
            // On the point, its box in the middle.
            #expect(abs(box.midX - 50) < 0.01 && abs(box.midY - 50) < 0.34, "\(symbol) at \(box.midX), \(box.midY)")
        }
    }

    /// `symbolSize` scales every shape as it does the circle.
    @Test func shapesScaleWithTheRadius() {
        let small = CGMutablePath()
        let big = CGMutablePath()
        PointSymbol.diamond.add(to: small, at: .zero, radius: 4)
        PointSymbol.diamond.add(to: big, at: .zero, radius: 8)
        #expect(abs(big.boundingBoxOfPath.width - 2 * small.boundingBoxOfPath.width) < 0.01)
    }

    /// Side by side (`position(by:)`), the width one bar would have is split in equal parts, each bar 0.7
    /// of its part in the middle of it (iOS 27, measured).
    @Test func groupedBarsShareTheirSlot() {
        let frame = TileFrame(start: 0, end: 30, low: 0, high: 10, size: CGSize(width: 300, height: 100), scale: 2)
        let days = SeriesColumns(x: [0, 10, 20], y: [4, 4, 4])
        var look = PlotLayer.Look()
        look.width = .ratio(0.5)
        look.group = .init(index: 1, count: 2)
        let box = PlotLayer(kind: .bars(slot: 10), top: days, look: look).path(in: frame).boundingBoxOfPath
        // The first slot's bars span 25 to 75; its second part 50 to 75, the bar 0.7 of 25 wide in it.
        #expect(abs(box.minX - (62.5 - 8.75)) < 0.26)
        let first = PlotLayer(kind: .bars(slot: 10), top: SeriesColumns(x: [0], y: [4]), look: look).path(in: frame)
        #expect(abs(first.boundingBoxOfPath.midX - 62.5) < 0.01)
        #expect(abs(first.boundingBoxOfPath.width - 17.5) < 0.26)
    }
}
