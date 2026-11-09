import CoreGraphics
import Foundation
import Testing

@testable import ChartEngine

@Suite struct PlotLayerTests {
    let days = SeriesColumns(x: [0, 10, 20, 30], y: [4, 9, 2, 7])

    /// Rectangles joined as Health joins a night's stages (`joined(outset:cornerRadius:)`): a core stage then a REM one
    /// above it, grown 1.5, bridged where they overlap, the corners into them rounded 5; the points Health's own
    /// `_buildConnectionFromStageRect:toStageRect:` gives for the same rectangles (iOS 27 simulator).
    @Test func joinedRectanglesAsHealthJoinsThem() {
        // y up from 0 to 400 in 400 points: a value v stands 400 - v down.
        let frame = TileFrame(start: 0, end: 400, low: 0, high: 400, size: CGSize(width: 400, height: 400), scale: 3)
        let tops = SeriesColumns(x: [10, 50], y: [174, 274])
        let ends = SeriesColumns(x: [50, 80], y: [109, 209])
        let path = TileDrawing.joinedRectsPath(
            tops,
            ends: ends,
            width: nil,
            height: nil,
            join: PlotLayer.Look.Join(outset: 1.5, cornerRadius: 5),
            in: frame
        )
        var points: [CGPoint] = []
        path.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint, .addLineToPoint: points.append(e.points[0])
            case .addCurveToPoint: points.append(e.points[2])
            default: break
            }
        }
        let bridge = [(43.5, 224.5), (48.5, 219.5), (48.5, 129.5), (56.5, 192.5), (51.5, 197.5), (51.5, 287.5)]
            .map { CGPoint(x: $0.0, y: $0.1) }
        let near = { (a: CGPoint, b: CGPoint) in abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9 }
        #expect(points.suffix(bridge.count).elementsEqual(bridge, by: near))
        // The grown rectangles themselves, rounded 5.75 (5 and half the growth).
        #expect(path.boundingBoxOfPath == CGRect(x: 8.5, y: 124.5, width: 73, height: 168))
    }

    /// Bars and areas stand on 0 unless on a base of their own; lines and points reach only their values.
    @Test func extentsReachWhatTheMarksStandOn() {
        let line = PlotLayer(kind: .line, top: days)
        #expect(line.extent(from: 0, to: 40)! == (2, 9))
        let bars = PlotLayer(kind: .bars(slot: 10), top: days)
        #expect(bars.extent(from: 0, to: 40)! == (0, 9))
        let ranges = PlotLayer(kind: .bars(slot: 10), top: days, base: SeriesColumns(x: days.x, y: [1, 3, 1, 5]))
        #expect(ranges.extent(from: 0, to: 40)! == (1, 9))
        #expect(PlotLayer(kind: .area, top: days).extent(from: 15, to: 40)! == (0, 7))
    }

    /// A bar reaches into the stretch from its slot before; nothing there reaches nothing.
    @Test func barsReachFromTheSlotBefore() {
        let bars = PlotLayer(kind: .bars(slot: 10), top: days)
        #expect(bars.extent(from: 35, to: 40)! == (0, 7))
        #expect(PlotLayer(kind: .line, top: days).extent(from: 35, to: 40) == nil)
    }

    /// Levels reach their values wherever x is; marks up the plot set no y.
    @Test func rulesReach() {
        let levels = PlotLayer(kind: .levels, top: SeriesColumns(x: [0], y: [12]))
        #expect(levels.extent(from: 500, to: 600)! == (12, 12))
        #expect(PlotLayer(kind: .marks, top: days).extent(from: 0, to: 40) == nil)
    }

    /// Spans reach from their lowest base to their highest top, not to 0, and stand in their slot's
    /// middle, several at an x as they come.
    @Test func spansGoFromBaseToTop() {
        let tops = SeriesColumns(x: [0, 0, 10], y: [9, 4, 6])
        let bases = SeriesColumns(x: [0, 0, 10], y: [7, 2, 6])
        let spans = PlotLayer(kind: .spans(offset: 5), top: tops, base: bases)
        #expect(spans.extent(from: 0, to: 20)! == (2, 9))
        let frame = TileFrame(start: 0, end: 20, low: 0, high: 10, size: CGSize(width: 200, height: 100), scale: 2)
        let box = spans.path(in: frame).boundingBoxOfPath
        #expect(abs(box.minX - 50) < 0.01 && abs(box.maxX - 150) < 0.01)
        #expect(abs(box.minY - 10) < 0.01 && abs(box.maxY - 80) < 0.01)
        #expect(spans.stroked)
    }

    /// Bars on a base go from it to their top, not down to 0.
    @Test func barsStandOnTheirBase() {
        let frame = TileFrame(start: 0, end: 40, low: 0, high: 10, size: CGSize(width: 400, height: 100), scale: 2)
        let bars = PlotLayer(kind: .bars(slot: 10), top: days, base: SeriesColumns(x: days.x, y: [2, 3, 1, 5]))
        let box = bars.path(in: frame).boundingBoxOfPath
        // Highest top 9 (y 10), lowest base 1 (y 90).
        #expect(abs(box.minY - 10) < 0.01)
        #expect(abs(box.maxY - 90) < 0.01)
    }

    /// Marks plotted along x only span the plot's height, or stand in its middle, and leave the scale alone.
    @Test func marksAcrossThePlotSpanItsHeight() {
        let frame = TileFrame(start: 0, end: 10, low: -50, high: 50, size: CGSize(width: 100, height: 60), scale: 2)
        var look = PlotLayer.Look()
        look.yInPlot = true
        look.width = .ratio(1)
        let bar = PlotLayer(kind: .rows(label: 0), top: SeriesColumns(x: [6], y: [1]), look: look)
        #expect(bar.extent(from: 0, to: 10) == nil)
        let box = bar.path(in: frame).boundingBoxOfPath
        #expect(abs(box.minY) < 0.01 && abs(box.height - 60) < 0.01 && abs(box.width - 60) < 0.01)
        let point = PlotLayer(kind: .points, top: SeriesColumns(x: [5], y: [0.5]), look: look).path(in: frame)
        #expect(abs(point.boundingBoxOfPath.midY - 30) < 0.01)
    }

    /// A bar from one value to another is round at both ends; a rule along x reaches half its width past
    /// its values, round.
    @Test func spansAndRulesAlongX() {
        let frame = TileFrame(start: 0, end: 10, low: 0, high: 10, size: CGSize(width: 100, height: 100), scale: 2)
        var look = PlotLayer.Look()
        look.shape = .span
        look.width = .ratio(1)
        look.yInPlot = true
        let span = PlotLayer(kind: .rows(label: 0), top: SeriesColumns(x: [5], y: [1]), base: SeriesColumns(x: [5], y: [2]), look: look)
        let box = span.path(in: frame).boundingBoxOfPath
        #expect(abs(box.minX - 20) < 0.01 && abs(box.maxX - 50) < 0.01)
        var rule = PlotLayer.Look()
        rule.shape = .capsule
        let line = PlotLayer(
            kind: .rects(width: nil, height: 2), top: SeriesColumns(x: [2], y: [5]), base: SeriesColumns(x: [6], y: [5]), look: rule
        )
        let drawn = line.path(in: frame).boundingBoxOfPath
        #expect(abs(drawn.minX - 19) < 0.01 && abs(drawn.maxX - 61) < 0.01 && abs(drawn.height - 2) < 0.01)
    }

    /// A curve by a parameter goes through its points in the order they come, reaching as high and low as they all do.
    @Test func curvesGoInTheOrderTheyCome() {
        let frame = TileFrame(start: -2, end: 2, low: -2, high: 2, size: CGSize(width: 40, height: 40), scale: 2)
        let circle = PlotLayer(kind: .curve, top: SeriesColumns(x: [1, 0, -1, 0, 1], y: [0, 1, 0, -1, 0]))
        let box = circle.path(in: frame).boundingBoxOfPath
        #expect(abs(box.minX - 10) < 0.01 && abs(box.maxX - 30) < 0.01)
        #expect(abs(box.minY - 10) < 0.01 && abs(box.maxY - 30) < 0.01)
        #expect(circle.extent(from: 0.5, to: 2).map { [$0.low, $0.high] } == [-1, 1])
        #expect(circle.stroked)
    }

    /// A rectangle at a name takes its share of the name's band, in its middle; down y, of what's under the row's name.
    /// An inset is taken off each side, as Swift Charts takes it.
    @Test func rectanglesAtNamesTakeTheirBand() {
        let frame = TileFrame(start: 0, end: 3, low: 0, high: 3, size: CGSize(width: 300, height: 120), scale: 3)
        let cell = PlotLayer(
            kind: .rects(width: .band(.ratio(0.5)), height: .band(.inset(2), label: 17.8)),
            top: SeriesColumns(x: [1], y: [3]),
            base: SeriesColumns(x: [2], y: [2]),
            look: PlotLayer.Look()
        )
        let box = cell.path(in: frame).boundingBoxOfPath
        // The band from 100 to 200 points; the row from 0 to 40, its name over the first 17.8: 22.2 less 4, in its middle.
        #expect(abs(box.minX - 125) < 0.01 && abs(box.maxX - 175) < 0.01)
        #expect(abs(box.minY - 19.8) < 0.01 && abs(box.maxY - 38) < 0.01)
        #expect(TileDrawing.BarWidth.inset(10).points(slot: 119.67) == 99.67)
    }

    @Test func rectanglesInsetPastTheirBandAreAsHighAsTheyOvershoot() {
        let frame = TileFrame(start: 0, end: 3, low: 0, high: 3, size: CGSize(width: 300, height: 120), scale: 3)
        let cell = PlotLayer(
            kind: .rects(width: .band(.ratio(0.5)), height: .band(.inset(12), label: 17.8)),
            top: SeriesColumns(x: [1], y: [3]),
            base: SeriesColumns(x: [2], y: [2]),
            look: PlotLayer.Look()
        )
        let box = cell.path(in: frame).boundingBoxOfPath
        // 22.2 under the name less 24 is 1.8 past nothing: 1.8 high, in the middle, as Swift Charts draws it.
        #expect(abs(box.minY - 28) < 0.01 && abs(box.maxY - 29.8) < 0.01)
    }

    @Test func barsInCalendarBandsAreAsLongAsTheirMonth() throws {
        let calendar = Calendar.current
        let january = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        let february = try #require(calendar.date(byAdding: .month, value: 1, to: january))
        let march = try #require(calendar.date(byAdding: .month, value: 1, to: february))
        // 59 days, 10 points a day.
        let frame = TileFrame(
            start: january.timeIntervalSince1970,
            end: march.timeIntervalSince1970,
            low: 0,
            high: 1,
            size: CGSize(width: 590, height: 100),
            scale: 1
        )
        var look = PlotLayer.Look()
        look.width = .ratio(0.7)
        look.band = .month
        let bars = PlotLayer(
            kind: .bars(slot: 30.44 * 86400),
            top: SeriesColumns(x: [january.timeIntervalSince1970, february.timeIntervalSince1970], y: [1, 1]),
            look: look
        )
        let box = bars.path(in: frame).boundingBoxOfPath
        // January's 217 points about its 15.5th day; February's 196 about its 14th, after January's 31.
        #expect(abs(box.minX - (155 - 108.5)) < 0.01)
        #expect(abs(box.maxX - (450 + 98)) < 0.01)
    }
}
