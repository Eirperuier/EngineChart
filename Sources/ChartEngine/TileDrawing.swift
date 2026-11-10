public import CoreGraphics
public import Foundation

/// Where values go in a tile: x from `start` to `end` across its width, y from
/// `low` at its bottom to `high` at its top. Points are the context's; the
/// context's scale sets how many pixel columns that is.
public struct TileFrame: Sendable {
    public var start: Double
    public var end: Double
    public var low: Double
    public var high: Double
    public var size: CGSize
    /// Pixels a point, as the tile is drawn (3 on a 3x screen).
    public var scale: Double

    public init(start: Double, end: Double, low: Double, high: Double, size: CGSize, scale: Double) {
        self.start = start
        self.end = end
        self.low = low
        self.high = high
        self.size = size
        self.scale = scale
    }

    public var pixelColumns: Int { Int((size.width * scale).rounded(.up)) }

    func x(_ value: Double) -> Double { (value - start) / (end - start) * size.width }
    func y(_ value: Double) -> Double { size.height - (value - low) / max(high - low, .leastNonzeroMagnitude) * size.height }
}

/// A series drawn into a tile with Core Graphics, as Health's graph draws its
/// tiles: what's in each pixel column, never more, so a tile of a million
/// points costs as much as one of a thousand.
public enum TileDrawing {
    /// A line through the series: in each pixel column from where it enters
    /// to its lowest and highest and out where it leaves.
    public static func linePath(_ pyramid: MinMaxPyramid, curve: Curve = .linear, in frame: TileFrame) -> CGPath {
        if curve != .linear, let points = sparse(pyramid, in: frame) {
            let path = CGMutablePath()
            curve.add(points, to: path)
            return path
        }
        // A column either side, so the line runs on into the next tile.
        let pitch = (frame.end - frame.start) / Double(frame.pixelColumns)
        let columns = pyramid.columns(
            from: frame.start - pitch, to: frame.end + pitch, count: frame.pixelColumns + 2
        )
        let path = CGMutablePath()
        var started = false
        for span in columns {
            guard let span else { continue }
            let entry = CGPoint(x: frame.x(span.firstX), y: frame.y(span.first))
            if started { path.addLine(to: entry) } else { path.move(to: entry); started = true }
            if span.low != span.high {
                let x = frame.x((span.firstX + span.lastX) / 2)
                let lowFirst = span.first - span.low < span.high - span.first
                path.addLine(to: CGPoint(x: x, y: frame.y(lowFirst ? span.low : span.high)))
                path.addLine(to: CGPoint(x: x, y: frame.y(lowFirst ? span.high : span.low)))
            }
            path.addLine(to: CGPoint(x: frame.x(span.lastX), y: frame.y(span.last)))
        }
        return path
    }

    /// The points a curve goes through in a tile, as they stand in it, where they're sparse enough for
    /// one to show (at most one every two pixels); nil where they crowd, drawn column by column then.
    /// Two either side, so each curve in the tile is bent as it is along the whole line.
    static func sparse(_ pyramid: MinMaxPyramid, in frame: TileFrame) -> [CGPoint]? {
        let series = pyramid.series
        let first = max(series.lowerBound(frame.start) - 2, 0)
        let past = min(series.lowerBound(frame.end) + 2, series.count)
        guard past - first <= frame.pixelColumns / 2 else { return nil }
        return (first..<past).map { CGPoint(x: frame.x(series.x[$0]), y: frame.y(series.y[$0])) }
    }

    /// `linePath` stroked into a context.
    public static func line(
        _ pyramid: MinMaxPyramid, in frame: TileFrame, context: CGContext, color: CGColor, width: Double,
        join: CGLineJoin = .round
    ) {
        context.saveGState()
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.setLineJoin(join)
        context.setLineCap(join == .round ? .round : .butt)
        context.addPath(linePath(pyramid, in: frame))
        context.strokePath()
        context.restoreGState()
    }

    /// How wide a bar is in its slot, as Swift Charts' `MarkDimension` for a bar's `width:`.
    public enum BarWidth: Sendable, Equatable {
        /// Swift Charts' own for a bar a calendar unit long (iOS 27, measured): 8 points, all of its
        /// slot where that's narrower.
        case automatic
        case fixed(Double)
        /// Of its slot.
        case ratio(Double)
        /// Its slot less this at each side (iOS 27, measured: `.inset(10)` in a band 119.67 wide is 99.67).
        case inset(Double)

        /// In points, for a slot `slot` points wide.
        public func points(slot: Double) -> Double {
            switch self {
            case .automatic: min(8, slot)
            case .fixed(let points): points
            case .ratio(let ratio): slot * ratio
            case .inset(let inset): slot - 2 * inset
            }
        }
    }

    /// Bars up from `base`, `slot` wide in x (a day, an hour): each its own
    /// rounded bar where they're wider than two pixels, else a column up to
    /// the highest in it.
    public static func barsPath(
        _ pyramid: MinMaxPyramid,
        slot: Double,
        base: Double = 0,
        bases: MinMaxPyramid? = nil,
        in frame: TileFrame,
        cornerRadius: Double = 1.5,
        shape: BarShape = .standing,
        width barWidth: BarWidth = .automatic,
        group: PlotLayer.Look.Group? = nil,
        clip: MarkClip? = nil,
        band: Calendar.Component? = nil,
        ends: [Double]? = nil
    ) -> CGPath {
        let series = pyramid.series
        let slotWidth = slot / (frame.end - frame.start) * frame.size.width
        let path = CGMutablePath()
        if slotWidth * frame.scale >= 2 {
            let first = series.lowerBound(frame.start - slot)
            let past = series.lowerBound(frame.end + slot)
            // As the card says (`BarMark(width:)`), else Swift Charts', rounded to a pixel, at least one.
            // A range drawn as a capsule is 8 points wide.
            let pixel = 1 / frame.scale
            // Side by side (`position(by:)`), as Swift Charts puts them (iOS 27, measured): the width one
            // bar would have split in equal parts, each bar 0.7 of its part in its middle.
            // A slot's bar's width, and how far off its slot's middle it stands beside others.
            func sized(_ slotWidth: Double) -> (width: Double, shift: Double) {
                let whole = barWidth.points(slot: slotWidth)
                let part = group.map { whole / Double(max($0.count, 1)) }
                let shift = group.map { -whole / 2 + whole / Double(max($0.count, 1)) * (Double($0.index) + 0.5) } ?? 0
                let rounded = ((part.map { $0 * 0.7 } ?? whole) * frame.scale).rounded() / frame.scale
                // None where it's none (a share of no band): nothing drawn.
                return (shape == .capsule ? 8 : whole <= 0 ? 0 : max(rounded, pixel), shift)
            }
            let even = sized(slotWidth)
            let calendar = Calendar.current
            // A bar's base is its own where the bars stand on others (stacked) or span a range.
            let under = bases.map(\.series.y)
            // Where its own stand on each other at an x (a ForEach's bars at one day), the tops others stand on.
            var footings: [Double: Set<Double>] = [:]
            // Only where two of its own share an x: the series is in order of x, so they're side by side.
            let repeated = past - first > 1 && (first + 1..<past).contains { series.x[$0] == series.x[$0 - 1] }
            if shape == .standing, repeated, let under {
                for index in first..<min(past, under.count) where under[index] != base {
                    footings[series.x[index], default: []].insert(under[index])
                }
            }
            for index in first..<past {
                // In its own unit's span, a month as long as it is; else its slot.
                var (middle, (width, shift)) = (series.x[index] + slot / 2, even)
                let at = Date(timeIntervalSince1970: series.x[index])
                if let ends, index < ends.count, ends[index] > series.x[index] {
                    middle = (series.x[index] + ends[index]) / 2
                    let wide = (ends[index] - series.x[index]) / (frame.end - frame.start) * frame.size.width
                    (width, shift) = sized(wide)
                } else if let band, let span = calendar.dateInterval(of: band, for: at) {
                    middle = span.start.timeIntervalSince1970 + span.duration / 2
                    (width, shift) = sized(span.duration / (frame.end - frame.start) * frame.size.width)
                }
                guard width > 0 else { continue }
                let x = frame.x(middle) + shift - width / 2
                let top = frame.y(series.y[index])
                let bottom = frame.y(under.map { index < $0.count ? $0[index] : base } ?? base)
                var rect = CGRect(x: x, y: min(top, bottom), width: width, height: abs(bottom - top))
                if let clip {
                    guard rect.height > 0 else { continue }
                    path.addPath(clip.path(in: rect))
                    continue
                }
                switch shape {
                case .capsule:
                    // At least round, however short the range.
                    if rect.height < width { rect = rect.insetBy(dx: 0, dy: (rect.height - width) / 2) }
                    path.addRoundedRect(in: rect, cornerWidth: width / 2, cornerHeight: width / 2)
                case .standing:
                    guard rect.height > 0 else { continue }
                    // Another of its own on it: square, as a bar under another layer's is (`.flat`).
                    if footings[series.x[index]]?.contains(series.y[index]) == true {
                        path.addRect(rect)
                        continue
                    }
                    let corner = min(cornerRadius, width / 2, rect.height)
                    // Rounded where it ends, square where it stands: up from its base, or down below 0.
                    let up = top <= bottom
                    let end = up ? rect.minY : rect.maxY
                    let foot = up ? rect.maxY : rect.minY
                    let inward = up ? corner : -corner
                    path.move(to: CGPoint(x: rect.minX, y: foot))
                    path.addLine(to: CGPoint(x: rect.minX, y: end + inward))
                    path.addQuadCurve(to: CGPoint(x: rect.minX + corner, y: end), control: CGPoint(x: rect.minX, y: end))
                    path.addLine(to: CGPoint(x: rect.maxX - corner, y: end))
                    path.addQuadCurve(to: CGPoint(x: rect.maxX, y: end + inward), control: CGPoint(x: rect.maxX, y: end))
                    path.addLine(to: CGPoint(x: rect.maxX, y: foot))
                    path.closeSubpath()
                case .flat:
                    guard rect.height > 0 else { continue }
                    path.addRect(rect)
                case .span:
                    guard rect.height > 0 else { continue }
                    let corner = min(cornerRadius, width / 2, rect.height / 2)
                    path.addRoundedRect(in: rect, cornerWidth: corner, cornerHeight: corner)
                }
            }
        } else {
            let columns = pyramid.columns(from: frame.start, to: frame.end, count: frame.pixelColumns)
            let unders = bases?.columns(from: frame.start, to: frame.end, count: frame.pixelColumns)
            let pixel = 1 / frame.scale
            for (index, span) in columns.enumerated() {
                guard let span else { continue }
                let top = frame.y(span.high)
                let bottom = frame.y(unders?[index]?.low ?? base)
                path.addRect(CGRect(x: Double(index) * pixel, y: min(top, bottom), width: pixel, height: abs(bottom - top)))
            }
        }
        return path
    }

    /// The area under a line down to its base (a series, or `base`): along the line's highest in each
    /// pixel column and back along the base's lowest.
    public static func areaPath(
        _ pyramid: MinMaxPyramid, base: MinMaxPyramid?, floor: Double = 0, curve: Curve = .linear, in frame: TileFrame
    ) -> CGPath {
        // Curved, along the top and back along the base, each through its own points.
        if curve != .linear, let tops = sparse(pyramid, in: frame), let first = tops.first, let last = tops.last {
            let path = CGMutablePath()
            curve.add(tops, to: path)
            if let base, let bottoms = sparse(base, in: frame) {
                curve.reversed.add(bottoms.reversed(), to: path, continuing: true)
            } else {
                path.addLine(to: CGPoint(x: last.x, y: frame.y(floor)))
                path.addLine(to: CGPoint(x: first.x, y: frame.y(floor)))
            }
            path.closeSubpath()
            return path
        }
        let pitch = (frame.end - frame.start) / Double(frame.pixelColumns)
        let count = frame.pixelColumns + 2
        let (from, to) = (frame.start - pitch, frame.end + pitch)
        let tops = pyramid.columns(from: from, to: to, count: count)
        let bottoms = base?.columns(from: from, to: to, count: count)
        let path = CGMutablePath()
        var along: [CGPoint] = []
        var back: [CGPoint] = []
        // One run of columns with points in it, closed down to the base.
        func close() {
            guard let first = along.first else { return }
            path.move(to: first)
            along.dropFirst().forEach { path.addLine(to: $0) }
            back.reversed().forEach { path.addLine(to: $0) }
            path.closeSubpath()
            along = []
            back = []
        }
        for (index, span) in tops.enumerated() {
            guard let span else { continue }
            for (x, y) in span.firstX == span.lastX ? [(span.firstX, span.high)] : [(span.firstX, span.first), (span.lastX, span.last)] {
                along.append(CGPoint(x: frame.x(x), y: frame.y(y)))
                back.append(CGPoint(x: frame.x(x), y: frame.y(bottoms?[index]?.low ?? floor)))
            }
        }
        close()
        return path
    }

    /// A dot at each point, `radius` round, of `symbol`'s shape; where points crowd a pixel column, at its
    /// lowest and highest. Health's point markers are 4 points round (HKLineSeriesPointMarkerStyle,
    /// HKChartSeriesPointMarker).
    public static func pointsPath(
        _ pyramid: MinMaxPyramid, radius: Double = 4, symbol: PointSymbol = .circle, in frame: TileFrame
    ) -> CGPath {
        let series = pyramid.series
        let path = CGMutablePath()
        func dot(_ x: Double, _ y: Double) {
            symbol.add(to: path, at: CGPoint(x: frame.x(x), y: frame.y(y)), radius: radius)
        }
        let reach = radius / frame.size.width * (frame.end - frame.start)
        let first = series.lowerBound(frame.start - reach)
        let past = series.lowerBound(frame.end + reach)
        if past - first <= frame.pixelColumns {
            for index in first..<past { dot(series.x[index], series.y[index]) }
        } else {
            for span in pyramid.columns(from: frame.start - reach, to: frame.end + reach, count: frame.pixelColumns) {
                guard let span else { continue }
                dot(span.firstX, span.low)
                if span.high != span.low { dot(span.firstX, span.high) }
            }
        }
        return path
    }

    /// A line across the tile at each value.
    public static func levelsPath(_ values: [Double], in frame: TileFrame) -> CGPath {
        let path = CGMutablePath()
        for value in values {
            path.move(to: CGPoint(x: 0, y: frame.y(value)))
            path.addLine(to: CGPoint(x: frame.size.width, y: frame.y(value)))
        }
        return path
    }

    /// A line up the tile at each x in it.
    public static func marksPath(_ xs: [Double], in frame: TileFrame) -> CGPath {
        let path = CGMutablePath()
        for x in xs where x >= frame.start && x <= frame.end {
            path.move(to: CGPoint(x: frame.x(x), y: 0))
            path.addLine(to: CGPoint(x: frame.x(x), y: frame.size.height))
        }
        return path
    }

    /// `RuleMark(x:yStart:yEnd:)`s: a line up from each base to its top, `offset` along x into its slot (a
    /// unit's middle), several at the same x as they come; stroked with the marks' `lineStyle`. One from
    /// a value to itself is a point, round where the line's cap is.
    public static func spansPath(_ tops: SeriesColumns, bases: SeriesColumns, offset: Double, in frame: TileFrame) -> CGPath {
        let path = CGMutablePath()
        let first = tops.lowerBound(frame.start - offset - 1)
        let past = tops.lowerBound(frame.end + 1)
        for index in first..<min(past, bases.count) {
            let x = frame.x(tops.x[index] + offset)
            guard x >= -16, x <= frame.size.width + 16 else { continue }
            path.move(to: CGPoint(x: x, y: frame.y(bases.y[index])))
            path.addLine(to: CGPoint(x: x, y: frame.y(tops.y[index])))
        }
        return path
    }

    /// Rules along x (`RuleMark(xStart:xEnd:y:)` with dashes) as lines along their middles, from each x to its end's x
    /// at its y, for their `lineStyle` to stroke, dashes and all, as Swift Charts strokes them (iOS 27, measured).
    public static func rulesPath(_ tops: SeriesColumns, ends: SeriesColumns, in frame: TileFrame) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<min(tops.count, ends.count) {
            let (left, right) = (frame.x(tops.x[index]), frame.x(ends.x[index]))
            guard max(left, right) >= 0, min(left, right) <= frame.size.width else { continue }
            let y = frame.y(tops.y[index])
            path.move(to: CGPoint(x: left, y: y))
            path.addLine(to: CGPoint(x: right, y: y))
        }
        return path
    }

    /// `RectangleMark`s: each from its x to its end's x and from its end's y up to its y; one at a value
    /// rather than across is `width` (`height`) points around it.
    /// A `.capsule` is a rule's line along x: round at its ends, which reach half its height past them.
    public static func rectsPath(
        _ tops: SeriesColumns, ends: SeriesColumns, width: RectSide?, height: RectSide?,
        shape: BarShape = .flat, edges: MarkEdges = MarkEdges(), clip: MarkClip? = nil, in frame: TileFrame
    ) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<min(tops.count, ends.count) {
            var (left, right) = (frame.x(tops.x[index]), frame.x(ends.x[index]))
            if let width { (left, right) = width.span(left, right) }
            guard right >= 0, left <= frame.size.width else { continue }
            var (top, bottom) = (frame.y(tops.y[index]), frame.y(ends.y[index]))
            if let height { (top, bottom) = height.span(top, bottom) }
            let rect = edges.apply(to: CGRect(x: min(left, right), y: min(top, bottom), width: abs(right - left), height: abs(bottom - top)))
            if let clip {
                path.addPath(clip.path(in: rect))
                continue
            }
            guard shape == .capsule else {
                path.addRect(rect)
                continue
            }
            let round = rect.height / 2
            path.addRoundedRect(in: rect.insetBy(dx: -round, dy: 0), cornerWidth: round, cornerHeight: round)
        }
        return path
    }

    /// `RectangleMark`s joined into one band, as Health draws the background of a night's sleep stages
    /// (HKSleepStageDaySeries `_drawStagesBackgroundWithRects:…`, read from HealthUI in the iOS 27 simulator): each
    /// rectangle (as `rectsPath` places it) grown `outset` on every side, ones that overlap merged, each rounded
    /// `cornerRadius` and half `outset`; and in order of their left edges, each bridged to the next. One in the same
    /// row is bridged middle to middle; one above or below by a band from the next one's left edge to this one's right
    /// (as wide as they overlap; across the gap where they don't), from inside the one to inside the other, its
    /// corners into them rounded `cornerRadius` on the sides they go on to where they reach 1.5 corners past it, else
    /// straight (going down, into the next rounded by as much as it reaches) (`_buildConnectionFromStageRect:
    /// toStageRect:`, the same as it in 2,940 cases of widths, rows and gaps).
    public static func joinedRectsPath(
        _ tops: SeriesColumns, ends: SeriesColumns, width: RectSide?, height: RectSide?, edges: MarkEdges = MarkEdges(),
        join: PlotLayer.Look.Join, in frame: TileFrame
    ) -> CGPath {
        var rects: [CGRect] = []
        for index in 0..<min(tops.count, ends.count) {
            var (left, right) = (frame.x(tops.x[index]), frame.x(ends.x[index]))
            if let width { (left, right) = width.span(left, right) }
            var (top, bottom) = (frame.y(tops.y[index]), frame.y(ends.y[index]))
            if let height { (top, bottom) = height.span(top, bottom) }
            let placed = CGRect(
                x: min(left, right), y: min(top, bottom), width: abs(right - left), height: abs(bottom - top)
            )
            let rect = edges.apply(to: placed)
            rects.append(rect.insetBy(dx: -join.outset, dy: -join.outset))
        }
        rects.sort { $0.minX < $1.minX }
        let path = CGMutablePath()
        // Off the tile by more than a corner, a rectangle's bridges can't reach into it.
        let reach = join.cornerRadius + join.outset + 1
        let shown = { (rect: CGRect) in rect.maxX >= -reach && rect.minX <= frame.size.width + reach }
        var merged: [CGRect] = []
        for rect in rects {
            if let last = merged.last, last.intersects(rect) {
                merged[merged.count - 1] = last.union(rect)
            } else {
                merged.append(rect)
            }
        }
        // Grown rectangles rounded half the growth more than the marks (Health's 5.75 about bars rounded 5).
        for rect in merged where shown(rect) {
            let corner = min(join.cornerRadius + join.outset / 2, rect.width / 2, rect.height / 2)
            path.addRoundedRect(in: rect, cornerWidth: corner, cornerHeight: corner)
        }
        let r = join.cornerRadius
        // A quarter circle's control points, as UIBezierPath draws one.
        let k = r * 0.552_284_749_831
        for (a, b) in zip(rects, rects.dropFirst()) where shown(a) || shown(b) {
            if abs(a.minY - b.minY) < 0.5 {
                path.addRect(CGRect(x: a.midX, y: a.minY, width: b.midX - a.midX, height: a.height))
                continue
            }
            let (x1, x2) = (b.minX, a.maxX)
            // A corner rounded into a rectangle only where it reaches 1.5 corners past the band.
            let (roundsThis, roundsNext) = (x1 - a.minX >= 1.5 * r, b.maxX - x2 >= 1.5 * r)
            if b.maxY <= a.minY {
                // Up to the next: round into this one's top before the band, into the next's bottom after it; else
                // straight in a corner deep.
                if roundsThis {
                    path.move(to: CGPoint(x: x1 - r, y: a.minY))
                    path.addCurve(
                        to: CGPoint(x: x1, y: a.minY - r), control1: CGPoint(x: x1 - r + k, y: a.minY),
                        control2: CGPoint(x: x1, y: a.minY - r + k)
                    )
                } else {
                    path.move(to: CGPoint(x: x1, y: a.minY + r))
                }
                path.addLine(to: CGPoint(x: x1, y: b.minY + r))
                if roundsNext {
                    path.addLine(to: CGPoint(x: x2 + r, y: b.maxY))
                    path.addCurve(
                        to: CGPoint(x: x2, y: b.maxY + r), control1: CGPoint(x: x2 + r - k, y: b.maxY),
                        control2: CGPoint(x: x2, y: b.maxY + r - k)
                    )
                } else {
                    path.addLine(to: CGPoint(x: x2, y: b.maxY - r))
                }
                path.addLine(to: CGPoint(x: x2, y: a.maxY - r))
            } else {
                // Down to the next: round into its top after the band (by as much as it reaches past the band where
                // that's less than 1.5 corners), into this one's bottom before it.
                path.move(to: CGPoint(x: x2, y: a.minY + r))
                let past = b.maxX - x2
                if roundsNext {
                    path.addLine(to: CGPoint(x: x2, y: b.minY - r))
                    path.addCurve(
                        to: CGPoint(x: x2 + r, y: b.minY), control1: CGPoint(x: x2, y: b.minY - r + k),
                        control2: CGPoint(x: x2 + r - k, y: b.minY)
                    )
                } else if past > 0 {
                    let q = past * 0.552_284_749_831
                    path.addLine(to: CGPoint(x: x2, y: b.minY + r - past))
                    path.addCurve(
                        to: CGPoint(x: x2 + past, y: b.minY + r), control1: CGPoint(x: x2, y: b.minY + r - past + q),
                        control2: CGPoint(x: x2 + past - q, y: b.minY + r)
                    )
                } else {
                    path.addLine(to: CGPoint(x: x2, y: b.minY + r))
                }
                path.addLine(to: CGPoint(x: x1, y: b.maxY - r))
                if roundsThis {
                    path.addLine(to: CGPoint(x: x1, y: a.maxY + r))
                    path.addCurve(
                        to: CGPoint(x: x1 - r, y: a.maxY), control1: CGPoint(x: x1, y: a.maxY + r - k),
                        control2: CGPoint(x: x1 - r + k, y: a.maxY)
                    )
                } else {
                    path.addLine(to: CGPoint(x: x1, y: a.maxY - r))
                }
            }
            path.closeSubpath()
        }
        return path
    }

    /// A curve through the points in the order they come, as a function plot by a parameter draws one
    /// (`LinePlot(x:y:t:domain:function:)`): not along x, so not thinned.
    public static func curvePath(_ points: SeriesColumns, in frame: TileFrame) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<points.count {
            let point = CGPoint(x: frame.x(points.x[index]), y: frame.y(points.y[index]))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    /// An area along x, up y (`AreaMark(xStart:xEnd:y:)`): through each point's end in order of y, back
    /// through their starts.
    public static func bandPath(_ starts: SeriesColumns, ends: SeriesColumns, in frame: TileFrame) -> CGPath {
        let path = CGMutablePath()
        let count = min(starts.count, ends.count)
        guard count > 0 else { return path }
        path.move(to: CGPoint(x: frame.x(ends.x[0]), y: frame.y(ends.y[0])))
        for index in 1..<count { path.addLine(to: CGPoint(x: frame.x(ends.x[index]), y: frame.y(ends.y[index]))) }
        for index in (0..<count).reversed() {
            path.addLine(to: CGPoint(x: frame.x(starts.x[index]), y: frame.y(starts.y[index])))
        }
        path.closeSubpath()
        return path
    }

    /// Bars along x in rows: each from its base (0) to its x, in the row a unit high whose top is its y,
    /// as thick as `width` says of what's under the `label` points at the row's top, in its middle;
    /// rounded where it ends, as Swift Charts draws a `BarMark(x:y:)` at a name.
    public static func rowsPath(
        _ bars: SeriesColumns, bases: [Double]?, label: Double, width: BarWidth, cornerRadius: Double,
        shape: BarShape = .standing, in frame: TileFrame
    ) -> CGPath {
        let path = CGMutablePath()
        // Where its own stand end to end in a row, the ends others start from.
        var footings: [Double: Set<Double>] = [:]
        if shape == .standing, let bases {
            for (y, from) in zip(bars.y, bases) where from != 0 { footings[y, default: []].insert(from) }
        }
        for index in 0..<bars.count {
            // A row lower than its label still gets a bar, as thick as the label overhangs it, as Swift Charts draws it.
            let (top, bottom) = (frame.y(bars.y[index]) + label, frame.y(bars.y[index] - 1))
            let thickness = abs(width.points(slot: bottom - top))
            let from = frame.x(bases.map { index < $0.count ? $0[index] : 0 } ?? 0)
            let to = frame.x(bars.x[index])
            let rect = CGRect(x: min(from, to), y: (top + bottom - thickness) / 2, width: abs(to - from), height: thickness)
            guard rect.width > 0, rect.maxX >= 0, rect.minX <= frame.size.width else { continue }
            let covered = footings[bars.y[index]]?.contains(bars.x[index]) == true
            let corner =
                shape == .flat || covered ? 0 : min(cornerRadius, rect.width / (shape == .span ? 2 : 1), thickness / 2)
            if shape == .span {
                path.addRoundedRect(in: rect, cornerWidth: corner, cornerHeight: corner)
                continue
            }
            // Square where it stands, round at its end.
            let (foot, end) = to >= from ? (rect.minX, rect.maxX) : (rect.maxX, rect.minX)
            let inward = to >= from ? -corner : corner
            path.move(to: CGPoint(x: foot, y: rect.minY))
            path.addLine(to: CGPoint(x: end + inward, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: end, y: rect.minY + corner), control: CGPoint(x: end, y: rect.minY))
            path.addLine(to: CGPoint(x: end, y: rect.maxY - corner))
            path.addQuadCurve(to: CGPoint(x: end + inward, y: rect.maxY), control: CGPoint(x: end, y: rect.maxY))
            path.addLine(to: CGPoint(x: foot, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }

    /// How wide (high) a rectangle is across its value (`RectangleMark(width:height:)`).
    public enum RectSide: Sendable, Equatable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
        /// So many points, about its value.
        case points(Double)
        /// Its share of the band it stands in, from its value to its end, in the band's middle, as Swift Charts puts
        /// one at a name (iOS 27, measured): a column's, or a row's under the `label` points its name keeps at its top.
        case band(BarWidth, label: Double = 0)

        public init(floatLiteral value: Double) { self = .points(value) }
        public init(integerLiteral value: Int) { self = .points(Double(value)) }

        /// Where it runs, in points, for a value at `start` whose band runs to `end`.
        func span(_ start: Double, _ end: Double) -> (Double, Double) {
            switch self {
            case .points(let points): return (start - points / 2, start + points / 2)
            case .band(let share, let label):
                let (from, to) = (min(start, end) + label, max(start, end))
                // Inset past nothing, as high as it overshoots, as Swift Charts draws it (iOS 27, measured: `.inset(10)` in a
                // band 16.67 high under its name is 3.33 high).
                let (middle, size) = ((from + to) / 2, abs(share.points(slot: to - from)))
                return (middle - size / 2, middle + size / 2)
            }
        }
    }

    /// How a bar's ends are drawn.
    public enum BarShape: Sendable, Equatable {
        /// Rounded at its top, square where it stands, as Health's bars (`byRoundingCorners:` top
        /// left and right, 1.5 points on a phone).
        case standing
        /// Round at both ends, 8 points wide, as Health's ranges (HKMinMaxSeries: heart rate's lowest
        /// to highest, a dot at each end).
        case capsule
        /// Square: a bar with others stacked on it.
        case flat
        /// Rounded at both ends: a bar from one value to another (`BarMark(xStart:xEnd:y:)`).
        case span
    }

    /// `barsPath` filled into a context.
    public static func bars(
        _ pyramid: MinMaxPyramid, slot: Double, base: Double = 0, in frame: TileFrame, context: CGContext,
        color: CGColor, cornerRadius: Double = 1.5
    ) {
        context.saveGState()
        context.setFillColor(color)
        context.addPath(barsPath(pyramid, slot: slot, base: base, in: frame, cornerRadius: cornerRadius))
        context.fillPath()
        context.restoreGState()
    }
}
