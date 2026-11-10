public import CoreGraphics
public import Foundation

/// One kind of mark drawn from one series, as a chart's marks of a kind and a series are
/// (docs/chart-engine.md §7: bars, stacked bars, ranges, lines, bands, points, rules and their spans): its
/// values thinned for drawing, and for bars and areas what they stand on — a series of its own
/// for stacked bars, ranges and bands, else 0.
public struct PlotLayer: Sendable {
    public enum Kind: Sendable, Equatable {
        /// Bars `slot` wide in x (a day), up from their base.
        case bars(slot: Double)
        case line
        /// Filled down to its base.
        case area
        case points
        /// A line across the plot at each value (`RuleMark(y:)`).
        case levels
        /// A line up the plot at each x (`RuleMark(x:)`).
        case marks
        /// A line from each base up to its top at its x, `offset` into its slot (`RuleMark(x:yStart:yEnd:)`).
        case spans(offset: Double)
        /// A rectangle from each x to its end (its base's x) and from its base up to its top; at a value
        /// rather than across, `width` (`height`) points wide (high) around it (`RectangleMark`).
        case rects(width: TileDrawing.RectSide?, height: TileDrawing.RectSide?)
        /// Bars along x, one a row a unit high whose top is its y (`BarMark(x: 4200, y: "Mon")`), from
        /// their base (0) to their x, under `label` points kept at each row's top for its name.
        case rows(label: Double)
        /// An area along x, up y (`AreaMark(xStart:xEnd:y:)`): from each point's start (its x) to its end
        /// (its base's x).
        case band
        /// A curve through its points in the order they come, not along x (a function plot by a parameter).
        case curve
    }

    public var kind: Kind
    public var top: MinMaxPyramid
    public var base: MinMaxPyramid?
    public var look: Look

    /// How its marks look beyond where they stand, as the card styles them.
    public struct Look: Sendable, Equatable {
        /// How its bars' ends are drawn.
        public var shape: TileDrawing.BarShape = .standing
        /// How wide its bars are in their slot, and how round where they end (`cornerRadius`).
        public var width: TileDrawing.BarWidth = .automatic
        public var cornerRadius = 1.5
        /// How its line, or its area's edges, go from point to point (`interpolationMethod`).
        public var curve = Curve.linear
        /// Its points' radius (`symbolSize`: Swift Charts' 50 square points, 4 round), and their shape.
        public var radius = 4.0
        public var symbol = PointSymbol.circle
        /// Its bars' place beside others at the same x (`position(by:)`): which of how many.
        public var group: Group?
        /// Its points outlined 2 points wide, the background inside, as Swift Charts draws a line's.
        public var hollow = false
        /// `symbol(.circle.strokeBorder(lineWidth: 2))`: its points outlined that wide inside their edge, nothing
        /// inside.
        public var border: Double?
        /// Its y a share of the plot's height, 0 at the bottom and 1 at the top, not a value on the scale:
        /// marks Swift Charts plots along x only (`BarMark(x:)`, `PointMark(x:)`, `RuleMark(xStart:xEnd:)`).
        /// They leave the scale alone.
        public var yInPlot = false
        /// `offset(x:y:)`: its marks moved, in points; `offset(xStart:xEnd:yStart:yEnd:)`: a rectangle's
        /// edges moved; `clipShape(_:)`: each bar or rectangle the shape in its frame.
        public var offset = CGSize.zero
        public var edges = MarkEdges()
        public var clip: MarkClip?
        /// A rule along x stroked along its middle rather than filled, for the dashes of its `lineStyle`
        /// (`RuleMark(xStart:xEnd:y:)`, `TileDrawing.rulesPath`).
        public var strokedRule = false
        /// Its bars each in their own unit's span of the calendar, a month 28 to 31 days, a day 23 to 25 hours,
        /// as Swift Charts draws marks one by one at a unit (iOS 27, measured); nil, each its slot.
        public var band: Calendar.Component?
        /// Its bars each from its x to its end here (bins, `.value("Price", bins[i])`), in order with its points.
        public var bandEnds: [Double]?
        /// `joined(by:outset:cornerRadius:)`: its rectangles drawn as one band (`TileDrawing.joinedRectsPath`); marks
        /// joined by another value are another layer's.
        public var join: Join?
        /// `blendMode(_:)`: its marks blended with the marks drawn before them, the chart's marks drawn as one picture
        /// (as Health draws a highlight's); nil, laid over them.
        public var blend: CGBlendMode?

        /// How a layer's rectangles join into one band: each grown `outset` points, its corners and the corners
        /// where one meets the next rounded `cornerRadius`.
        public struct Join: Sendable, Equatable {
            public var outset: Double
            public var cornerRadius: Double

            public init(outset: Double = 1.5, cornerRadius: Double = 5) {
                self.outset = outset
                self.cornerRadius = cornerRadius
            }
        }

        public struct Group: Sendable, Equatable {
            public var index: Int
            public var count: Int

            public init(index: Int, count: Int) {
                self.index = index
                self.count = count
            }
        }

        public init() {}
    }

    public init(kind: Kind, top: SeriesColumns, base: SeriesColumns? = nil, look: Look = Look()) {
        self.kind = kind
        self.top = MinMaxPyramid(top)
        self.base = base.map(MinMaxPyramid.init)
        self.look = look
    }

    /// What the y scale has to show of it from `start` to `end` (x): its lowest and highest there,
    /// bars and areas with what they stand on; a level wherever it's shown; nil for nothing there
    /// or a layer that sets no y (`marks`).
    public func extent(from start: Double, to end: Double) -> (low: Double, high: Double)? {
        if look.yInPlot { return nil }
        switch kind {
        case .marks: return nil
        case .rows:
            // The rows its bars stand in.
            guard let low = top.series.y.min(), let high = top.series.y.max() else { return nil }
            return (low - 1, high)
        case .rects:
            // Every one that reaches into what's shown, from wherever it starts: they're few.
            let ends = base?.series.x ?? top.series.x
            let bottoms = base?.series.y ?? top.series.y
            var found: (low: Double, high: Double)?
            for index in top.series.x.indices where top.series.x[index] < end && ends[index] >= start {
                let (a, b) = (top.series.y[index], bottoms[index])
                found = (min(found?.low ?? .infinity, a, b), max(found?.high ?? -.infinity, a, b))
            }
            return found
        case .band, .curve:
            guard let low = top.series.y.min(), let high = top.series.y.max() else { return nil }
            return (low, high)
        case .levels:
            let values = top.series.y
            guard let low = values.min(), let high = values.max() else { return nil }
            return (low, high)
        case .bars(let slot):
            return reach(from: start - slot, to: end, standing: true)
        case .area:
            return reach(from: start, to: end, standing: true)
        case .line, .points:
            return reach(from: start, to: end, standing: false)
        case .spans(let offset):
            guard let top = top.columns(from: start - offset, to: end, count: 1).first ?? nil else { return nil }
            guard let under = base?.columns(from: start - offset, to: end, count: 1).first ?? nil else {
                return (top.low, top.high)
            }
            return (min(top.low, under.low), max(top.high, under.high))
        }
    }

    private func reach(from start: Double, to end: Double, standing: Bool) -> (low: Double, high: Double)? {
        guard let span = top.columns(from: start, to: end, count: 1).first ?? nil else { return nil }
        var (low, high) = (span.low, span.high)
        guard standing else { return (low, high) }
        if let base {
            if let under = base.columns(from: start, to: end, count: 1).first ?? nil {
                (low, high) = (min(low, under.low), max(high, under.high))
            }
        } else {
            (low, high) = (min(low, 0), max(high, 0))
        }
        return (low, high)
    }

    /// Its shape in a tile: what's filled for bars, areas and points, what's stroked for lines and rules.
    public func path(in frame: TileFrame) -> CGPath {
        let drawn = unmoved(in: frame)
        guard look.offset != .zero else { return drawn }
        var moved = CGAffineTransform(translationX: look.offset.width, y: look.offset.height)
        return drawn.copy(using: &moved) ?? drawn
    }

    private func unmoved(in frame: TileFrame) -> CGPath {
        var frame = frame
        if look.yInPlot { (frame.low, frame.high) = (0, 1) }
        return switch kind {
        case .bars(let slot):
            TileDrawing.barsPath(
                top,
                slot: slot,
                bases: base,
                in: frame,
                cornerRadius: look.cornerRadius,
                shape: look.shape,
                width: look.width,
                group: look.group,
                clip: look.clip,
                band: look.band,
                ends: look.bandEnds
            )
        case .line: TileDrawing.linePath(top, curve: look.curve, in: frame)
        case .area: TileDrawing.areaPath(top, base: base, curve: look.curve, in: frame)
        case .band: TileDrawing.bandPath(top.series, ends: base?.series ?? top.series, in: frame)
        case .curve: TileDrawing.curvePath(top.series, in: frame)
        case .points:
            // Hollow, outlined along the middle of its 2 points; bordered, along the middle of the border inside.
            TileDrawing.pointsPath(
                top,
                radius: look.radius - (look.border ?? (look.hollow ? 2 : 0)) / 2,
                symbol: look.symbol,
                in: frame
            )
        case .levels: TileDrawing.levelsPath(top.series.y, in: frame)
        case .marks: TileDrawing.marksPath(top.series.x, in: frame)
        case .spans(let offset):
            TileDrawing.spansPath(top.series, bases: base?.series ?? top.series, offset: offset, in: frame)
        case .rects where look.strokedRule:
            TileDrawing.rulesPath(top.series, ends: base?.series ?? top.series, in: frame)
        case .rects(let width, let height) where look.join != nil:
            TileDrawing.joinedRectsPath(
                top.series, ends: base?.series ?? top.series, width: width, height: height, edges: look.edges,
                join: look.join ?? PlotLayer.Look.Join(), in: frame
            )
        case .rects(let width, let height):
            TileDrawing.rectsPath(
                top.series, ends: base?.series ?? top.series, width: width, height: height, shape: look.shape, edges: look.edges,
                clip: look.clip, in: frame
            )
        case .rows(let label):
            TileDrawing.rowsPath(
                top.series, bases: base?.series.y, label: label, width: look.width, cornerRadius: look.cornerRadius,
                shape: look.shape, in: frame
            )
        }
    }

    /// Whether its shape is stroked rather than filled.
    public var stroked: Bool {
        switch kind {
        case .line, .levels, .marks, .spans, .curve: true
        case .rects: look.strokedRule
        case .bars, .area, .points, .rows, .band: false
        }
    }
}
