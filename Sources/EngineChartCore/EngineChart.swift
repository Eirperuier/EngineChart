#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI

    /// A Chart drawn by the engine (docs/chart-engine.md §6) from the marks Swift Charts would draw, as
    /// the card wrote them: `BarMark(x: .value("Day", p.start, unit: .day), y: …)`, scrolling with
    /// `chartScrollableAxes`, showing `chartXVisibleDomain(length:)` at once, kept at and moved to
    /// `chartScrollPosition(x: $position)`, reaching as far as `chartXScale(domain:)` and its marks.
    /// What the card loads into its state as it scrolls comes back here as marks and is drawn where it
    /// is; changing how much shows changes the chart as Health's does. A touch held tells
    /// `chartXSelection` the x under it.
    /// Where WidgetKit draws it (`cardHostsUIKitViews`), where its view can't be, it's drawn as it opens, as SwiftUI's
    /// paths and words (EngineChartStill).
    struct EngineChart: View {
        var marks: [ChartNode]
        var axes: ChartAxes
        /// Where its marks stand, for the annotations over them.
        var place: EnginePlace?
        /// `chartXSelection(range:)`'s binding.
        @Environment(\.chartRangeSelection) private var rangeSelection
        @Environment(\.chartYRangeSelection) private var yRangeSelection
        @Environment(\.fontResolutionContext) private var fonts
        @Environment(\.chartHostsUIKitViews) private var hostsUIKitViews

        var body: some View {
            #if canImport(UIKit) && !os(watchOS)
                if !hostsUIKitViews {
                    EngineChartStill(chart: self)
                } else {
                    EngineChartHost(chart: self)
                }
            #else
                EngineChartStill(chart: self)
            #endif
        }

        /// What the marks draw: a layer for each kind of mark and series, in the order the card first
        /// wrote them. The first is the one a summary, a pick and a swipe go by.
        struct Drawn: Equatable {
            var layers: [Layer] = []
            /// The names along x where it reads them (`.value("Day", "Mon")`), in the order first
            /// plotted: each a band a unit wide, the first from 0.
            var categories: [String] = []
            /// The names down y (`BarMark(x: 4200, y: "Mon")`), top first: each a row a unit high.
            var rows: [String] = []

            /// The marks of one kind and series: their points in order of x, what bars and areas stand on
            /// where not on 0 (stacked, a range), the color, and the calendar unit each bar spans.
            struct Layer: Equatable {
                var kind: Kind
                /// The series' name, `foregroundStyle(by:)`'s or `series:`'s; "" for none. Only
                /// `foregroundStyle(by:)`'s gives it a color of its own (`styled`), as in Swift Charts.
                var name = ""
                var styled = false
                var x: [Double] = []
                var y: [Double] = []
                var base: [Double]?
                var color: Color?
                /// The marks' `opacity`.
                var opacity: Double?
                var unit: Calendar.Component?
                var label = ""
                /// `stacking: .unstacked`; `.normalized` and `.center`, how the stack stands.
                var unstacked = false
                var stacking: String?
                /// Each point's own value, once stacked on others.
                var values: [Double]?
                /// The marks' `lineStyle`.
                var lineStyle: StrokeStyle?
                /// Bars' `width:` and `cornerRadius`, where the card gave them.
                var barWidth: TileDrawing.BarWidth?
                var cornerRadius: Double?
                /// `interpolationMethod`, `symbolSize`.
                var curve: Curve?
                var symbolSize: Double?
                /// Rectangles' right edges, and their width and height in points where they're at a value
                /// rather than spanning from one to another (`RectangleMark(x:y:width:height:)`).
                var ends: [Double]?
                var rectWidth: Double?
                var rectHeight: Double?
                /// A rectangle's share of the band it stands in, at a name (`width: .ratio(0.5)`; 0.7 by default).
                var rectBandWidth: TileDrawing.BarWidth?
                var rectBandHeight: TileDrawing.BarWidth?
                /// At names along x, each a band of 1.
                var banded = false
                /// Plotted one way only: its x (y) a share of the plot's width (height), across it the
                /// other way or in its middle.
                var xInPlot = false
                var yInPlot = false
                /// Bars from one value to another, rounded at both ends.
                var span = false
                /// Bars at numbers along x, without a unit: each in the middle of its value, as Swift Charts
                /// puts them (iOS 27, measured: 8 points wide, the last half past the plot's end), a slot the
                /// least step between any of the chart's.
                var centered = false
                var step: Double?
                /// A rule along x, drawn as a rectangle a line's width high.
                var rule = false
                /// Its points' shape (`symbol(_:)`, `symbol(by:)`): drawn at a line's points too, hollow.
                var symbol: PointSymbol?
                /// `symbol(.circle.strokeBorder(lineWidth: 2))`: the shape's border's width, nothing inside it.
                var border: Double?
                /// `lineStyle(by:)`: its value's place among them, for its dashes.
                var dash: Int?
                /// `symbolSize(by:)`'s value.
                var sizeBy: EngineChart.Sized?
                /// `position(by:)`: side by side with the other values' bars, its value's place among them.
                var side: String?
                var group: PlotLayer.Look.Group?
                /// `offset`, `clipShape`, `zIndex`, `shadow` and `blur`, as the card gave them.
                var offset = CGSize.zero
                var edges = MarkEdges()
                var clip: MarkClip?
                /// `joined(by:outset:cornerRadius:)`: its rectangles one band, a layer for each value they're joined by
                /// (the modifier, its value with it, parts layers as styles do).
                var join: PlotLayer.Look.Join?
                /// `blendMode(_:)`: blended with the marks drawn before it.
                var blend: CGBlendMode?
                var zIndex = 0.0
                var shadow: ChartSeries.Shadow?
                var blur: Double?
                /// `foregroundStyle(_:)` given a style that isn't a color (a gradient), over each mark's frame,
                /// or over the plot (`alignsMarkStylesWithPlotArea()`).
                var style: ChartValue?
                var alignsWithPlot = false
                /// Its place as first made (`id`), and, for marks in another's `mask { … }`, that one's: shown
                /// only through them, on the chart's scale as Swift Charts puts them (iOS 27, measured: they
                /// widen the domain too), never stacked.
                var id = 0
                var maskOf: Int?
                /// What VoiceOver says of each point where the card said (`accessibilityLabel`, `…Value`,
                /// `…Hidden`), and the name `foregroundStyle(by:)` gives its series' values ("Team").
                var speech: [ChartSpeech?]?
                /// Each point's place among all the marks as written: bars at one x stack in that order.
                var sequence: [Int] = []
                var seriesLabel = ""
                /// The series VoiceOver names it by: its style's value, else its shape's, line style's or size's by
                /// name, as Swift Charts reads them; and the size it's given by a number, read after its value.
                var spokenSeries: String?
                var spokenSize: Double?

                /// `spans`: `RuleMark(x:yStart:yEnd:)`, a line from each base up to its top.
                /// `band`: `AreaMark(xStart:xEnd:y:)`, an area along x from its starts to its ends, up y.
                enum Kind: Equatable { case bar, line, area, point, levels, marks, spans, rect, row, band, curve }

                /// A card's plot's marks (`BarPlot`), drawn as Swift Charts draws a vectorized plot; else marks one by
                /// one, which at a calendar unit stand in its band (`Drawn.marksAtUnits`).
                var plotted = false

                /// Whether its marks are at a calendar unit and drawn as Swift Charts draws marks there: in the unit's
                /// band, a bar 0.7 of it, a point in its middle, x reaching each band's end (iOS 27, measured).
                var inUnitBands: Bool { unit != nil && !plotted && kind != .levels }

                /// Bars at bins (`.value("Price", bins[i])`): each in its bin's band, from its x to its end (`ends`),
                /// 0.7 of it, as Swift Charts draws a ChartBinRange (iOS 27, measured).
                var binned = false

                /// Whether its points are periods a unit long (bars, spans with a unit) rather than moments.
                var periods: Bool { (kind == .bar && !centered) || (kind == .spans && unit != nil) }

                /// A bar's width in seconds: its unit's, else the least step between points.
                var slot: Double {
                    if let unit { return EngineChart.length(of: unit) }
                    if xInPlot { return step ?? 1 }
                    if banded { return 1 }
                    if let step { return step }
                    let steps = zip(x.dropFirst(), x).map { $0 - $1 }.filter { $0 > 0 }
                    return steps.min() ?? 86_400
                }

                var mark: ChartSeries.Mark {
                    switch kind {
                    case .bar: .bars(slot: slot)
                    case .line: .line
                    case .area: .area
                    case .point: .points
                    case .levels: .levels
                    case .marks: .marks
                    // In the middle of its unit, as Swift Charts puts a rule at a period.
                    case .spans: .spans(offset: unit == nil ? 0 : slot / 2)
                    case .rect:
                        .rects(
                            width: rectBandWidth.map { .band($0) } ?? rectWidth.map { .points($0) },
                            height: rectBandHeight.map { .band($0, label: EngineChart.rowLabel) }
                                ?? rectHeight.map { .points($0) }
                        )
                    case .row: .rows(label: yInPlot ? 0 : EngineChart.rowLabel)
                    case .band: .band
                    case .curve: .curve
                    }
                }
            }

            private var first: Layer? { layers.first }
            var x: [Double] { first?.x ?? [] }
            var line: Bool { first.map { !$0.periods } ?? false }
            var unit: Calendar.Component? { first?.unit }
            var label: String { first?.label ?? "" }

            /// Marks at a calendar unit written one by one (a ForEach's), each in its unit's band as Swift Charts
            /// draws them, rather than a plot's: x runs from the first band's start to the last's end.
            var marksAtUnits: Bool { layers.contains(where: \.inUnitBands) || layers.contains(where: \.binned) }

            /// Only levels, `RuleMark(y:)`s, nothing along x.
            var levelsOnly: Bool { !layers.isEmpty && layers.allSatisfy { $0.kind == .levels } }

            /// Nothing plotted along x (`BarMark(y:)`, `PointMark(y:)`): x is the plot's width, 0 to 1,
            /// without an axis.
            var xInPlot: Bool { !layers.isEmpty && layers.allSatisfy { $0.xInPlot || $0.kind == .levels } && !levelsOnly }

            /// Nothing plotted along y (`BarMark(x:)`, `PointMark(x:)`): no y axis.
            var yInPlot: Bool { !layers.isEmpty && layers.allSatisfy(\.yInPlot) }

            /// What x reaches from and to: the layers' first and last points, bars to their slot's end.
            var reach: (Double, Double)? {
                // Marks across the plot's width reach wherever the rest do.
                let along = layers.contains { !$0.xInPlot && $0.kind != .levels }
                let spans = layers.filter { $0.kind != .levels && !$0.x.isEmpty && !(along && $0.xInPlot) }.map { layer in
                    // A row's bar from its base, which may be further back than any end.
                    let from =
                        layer.kind == .row ? min(layer.x.min() ?? 0, layer.base?.min() ?? .infinity)
                        : layer.kind == .band || layer.kind == .curve ? layer.x.min() ?? 0 : layer.x[0]
                    let spread = layer.kind == .row || layer.kind == .curve
                    let to = spread ? layer.x.max() ?? 0 : layer.x[layer.x.count - 1]
                    // One by one at a unit, to the end of the last one's band in the calendar (October's on the 31st's end,
                    // November 1, where Swift Charts leaves its label out).
                    if layer.ends == nil, layer.inUnitBands, let unit = layer.unit,
                        let band = Calendar.current.dateInterval(of: unit, for: Date(timeIntervalSince1970: to))
                    {
                        return (from, band.end.timeIntervalSince1970)
                    }
                    return (from, layer.ends?.max() ?? to + (layer.periods ? layer.slot : 0))
                }
                guard let from = spans.map(\.0).min(), let to = spans.map(\.1).max() else { return nil }
                return (from, to)
            }

            /// Whether the bars' points are a bar's unit apart, as a chart's are once loaded at its grain —
            /// not the days a chart of months still has from before its span changed. Lines, and bars
            /// without a unit, fit as they are; no points don't.
            var fits: Bool {
                guard let first, first.periods, let unit = first.unit else { return true }
                let steps = zip(first.x.dropFirst(), first.x).map { $0 - $1 }.filter { $0 > 0 }.sorted()
                guard !steps.isEmpty else { return false }
                let ratio = steps[steps.count / 2] / EngineChart.length(of: unit)
                return ratio > 0.5 && ratio < 1.6
            }

            /// No points in any layer, as a chart waiting for its new grain is drawn.
            var emptied: Drawn {
                var drawn = self
                for index in drawn.layers.indices {
                    (drawn.layers[index].x, drawn.layers[index].y, drawn.layers[index].base) = ([], [], nil)
                    drawn.layers[index].values = nil
                }
                return drawn
            }

            /// Bars, and areas, of several series at the same x stand on each other, as Swift Charts'
            /// do unless `stacking: .unstacked`: each on the ones before it, below 0 down from those below.
            mutating func stack() {
                // A series' own bars at one place stand on each other too, as a ForEach's do in Swift Charts.
                // Ascending, as a series in time is, tells it without a set: a chart of 88,000 points is evaluated often.
                let repeats = { (values: [Double]) -> Bool in
                    if zip(values, values.dropFirst()).allSatisfy({ $0 < $1 }) { return false }
                    return Set(values).count < values.count
                }
                // Bars along x in the same row stand end to end, as Swift Charts' do.
                let rowed = layers.indices.filter {
                    layers[$0].kind == .row && layers[$0].base == nil && !layers[$0].unstacked && layers[$0].group == nil
                        && layers[$0].maskOf == nil
                }
                if rowed.count > 1 || rowed.contains(where: { repeats(layers[$0].y) }) {
                    var right: [Double: Double] = [:]
                    var left: [Double: Double] = [:]
                    for index in rowed {
                        var base: [Double] = []
                        var end: [Double] = []
                        for (x, y) in zip(layers[index].x, layers[index].y) {
                            let from = x < 0 ? left[y, default: 0] : right[y, default: 0]
                            base.append(from)
                            end.append(from + x)
                            if x < 0 { left[y] = from + x } else { right[y] = from + x }
                        }
                        layers[index].values = layers[index].x
                        (layers[index].base, layers[index].x) = (base, end)
                    }
                }
                for kind in [Layer.Kind.bar, .area] {
                    let stacked = layers.indices.filter {
                        layers[$0].kind == kind && layers[$0].base == nil && !layers[$0].unstacked && layers[$0].group == nil
                            && layers[$0].maskOf == nil
                    }
                    let method = stacked.compactMap { layers[$0].stacking }.first { $0 == "normalized" || $0 == "center" }
                    let repeated = kind == .bar && stacked.contains { repeats(layers[$0].x) }
                    guard stacked.count > 1 || method != nil || repeated else { continue }
                    var above: [Double: Double] = [:]
                    var below: [Double: Double] = [:]
                    // Bars at an x stand on each other in the order they're written (iOS 27, measured: C written
                    // before A is under it, whatever order the series first came in); areas a series on another.
                    var points = stacked.flatMap { index in layers[index].x.indices.map { (layer: index, point: $0) } }
                    if kind == .bar {
                        let sequences = layers.map(\.sequence)
                        let written = { (layer: Int, point: Int) in point < sequences[layer].count ? sequences[layer][point] : 0 }
                        points.sort { written($0.layer, $0.point) < written($1.layer, $1.point) }
                    }
                    var bases = stacked.reduce(into: [Int: [Double]]()) { $0[$1] = layers[$1].y.map { _ in 0 } }
                    var tops = bases
                    for (index, point) in points {
                        let (x, y) = (layers[index].x[point], layers[index].y[point])
                        let from = y < 0 ? below[x, default: 0] : above[x, default: 0]
                        bases[index]![point] = from
                        tops[index]![point] = from + y
                        if y < 0 { below[x] = from + y } else { above[x] = from + y }
                    }
                    for index in stacked {
                        layers[index].values = layers[index].y
                        layers[index].base = bases[index]
                        layers[index].y = tops[index] ?? layers[index].y
                    }
                    // `.normalized`: each x's stack its share of the whole, 0 to 100 as Swift Charts' axis reads
                    // it; `.center`: each x's stack about 0 (iOS 27, measured).
                    guard let method else { continue }
                    for index in stacked {
                        let place = { (x: Double, value: Double) -> Double in
                            let (up, down) = (above[x, default: 0], below[x, default: 0])
                            if method == "center" { return value - (up + down) / 2 }
                            let whole = up - down
                            return whole > 0 ? value / whole * 100 : 0
                        }
                        layers[index].y = zip(layers[index].x, layers[index].y).map(place)
                        layers[index].base = layers[index].base.map { zip(layers[index].x, $0).map(place) }
                    }
                }
            }
        }

        /// A plotted value as the engine reads it: a number, a date in seconds since 1970; nil for a name.
        static func number(_ datum: Plots.Datum) -> Double? {
            switch datum {
            case .number(let number): number
            case .date(let date): date.timeIntervalSince1970
            case .text: nil
            }
        }

        /// Where the calendar unit `value` (seconds since 1970) falls in starts.
        static func start(of unit: Calendar.Component, at value: Double) -> Double? {
            let span = Calendar.current.dateInterval(of: unit, for: Date(timeIntervalSince1970: value))
            return span?.start.timeIntervalSince1970
        }

        static func length(of unit: Calendar.Component) -> Double {
            switch unit {
            case .second: 1
            case .minute: 60
            case .hour: 3_600
            case .day: 86_400
            case .weekOfYear, .weekOfMonth: 7 * 86_400
            case .month: 30.44 * 86_400
            case .year: 365.25 * 86_400
            default: 86_400
            }
        }

        /// The marks' points along x (times or numbers) and y (numbers), a layer for each kind of mark
        /// and series.
        /// `times` keeps what each x value read as: a day reads as its start in the reader's zone, worked
        /// out again for every mark each time the card changes otherwise.
        static func drawn(_ marks: [ChartNode], times: inout [ChartValue: Double], axes: ChartAxes = ChartAxes()) -> Drawn {
            var layers: [Drawn.Layer] = []
            var places: [LayerKey: Int] = [:]
            var pairs: [[(x: Double, y: Double, base: Double?, end: Double?)]] = []
            var speeches: [[ChartSpeech?]] = []
            var sequences: [[Int]] = []
            var written = 0
            // Styled by numbers: a shade of a scale each, as Swift Charts styles them, rather than a series each.
            let shades = EngineShades(marks, axes: axes)
            // The values `symbol(by:)`, `position(by:)`, `lineStyle(by:)` and `symbolSize(by:)` name, in the
            // order the marks first name them; the most `symbolSize(by:)` sizes by.
            var shapes: [String] = []
            var sides: [String] = []
            var dashes: [String] = []
            var sizeNames: [String] = []
            var sizeMost = 0.0
            var sizeLeast = Double.infinity
            func read(_ value: ChartValue?) -> Double? {
                guard let value else { return nil }
                // Numbers and moments as they are: only what's read as a date from words is worth keeping read.
                switch value {
                case .number(let number): return number
                case .date(let date): return date.timeIntervalSince1970
                default: break
                }
                if let known = times[value] { return known }
                let read: Double? =
                    switch Plots.datum(value) {
                    case .date(let date): date.timeIntervalSince1970
                    case .number(let number): number
                    default: nil
                    }
                if let read {
                    if times.count > 10_000 { times = [:] }
                    times[value] = read
                }
                return read
            }
            /// `.value("Day", p.start, unit: .day)`: the value, and the symbol for its label and unit.
            var categories: [String] = []
            var category: [String: Int] = [:]
            var rows: [String] = []
            var row: [String: Int] = [:]
            func plotted(_ node: ChartNode, _ name: String) -> (value: Double, symbol: ChartSymbol)? {
                guard case .symbol(let symbol)? = node.arguments[name] else { return nil }
                if let value = read(symbol.arguments["value"]) { return (value, symbol) }
                guard case .text(let text)? = Plots.datum(symbol.arguments["value"]) else { return nil }
                // A name down y: its row, numbered as they first come.
                if name.hasPrefix("y") {
                    if let known = row[text] { return (Double(known), symbol) }
                    row[text] = rows.count
                    rows.append(text)
                    return (Double(rows.count - 1), symbol)
                }
                // A name along x: its band's start, the names numbered as they first come.
                if let known = category[text] { return (Double(known), symbol) }
                category[text] = categories.count
                categories.append(text)
                return (Double(categories.count - 1), symbol)
            }
            func walk(_ nodes: [ChartNode], maskOf: Int? = nil) {
                for node in nodes {
                    defer { for children in node.content.values { walk(children, maskOf: maskOf) } }
                    let fromPlot = node.modifiers.contains { $0.name == ChartNode.plotted }
                    var x = plotted(node, "x")
                    // At a bin: a bar its band, from its lower bound to its upper; any other mark the band's middle.
                    var bin: Double?
                    if x == nil, case .symbol(let at)? = node.arguments["x"],
                        let (low, high) = Plots.binRange(at.arguments["value"]), let from = Self.number(low),
                        let to = Self.number(high)
                    {
                        let bar = node.component == "BarMark"
                        (x, bin) = ((bar ? from : (from + to) / 2, at), bar ? to : nil)
                    }
                    // One by one at a calendar unit, in the band of the unit it falls in (iOS 27, measured: October 31
                    // a month's bar is in October's); a plot's where it is.
                    if !fromPlot, let at = x, let unit = ChartValues.calendarComponent(at.symbol.arguments["unit"]),
                        let start = Self.start(of: unit, at: at.value)
                    {
                        x = (start, at.symbol)
                    }
                    let y = plotted(node, "y")
                    let range = plotted(node, "yStart").flatMap { low in plotted(node, "yEnd").map { (low, $0) } }
                    let across = plotted(node, "xStart").flatMap { from in plotted(node, "xEnd").map { (from, $0) } }
                    // Plotted one way only, a mark spans the plot the other way, or stands in its middle.
                    let (noX, noY) = (x == nil && across == nil, y == nil && range == nil)
                    let kind: Drawn.Layer.Kind
                    // What it's at: a level only its y; a mark up the plot only its x; a bar from its base, a
                    // rectangle to its end.
                    var point: (x: Double, y: Double, base: Double?, end: Double?)
                    var (xInPlot, yInPlot, span, centered) = (false, false, false, false)
                    var ruleHeight: Double?
                    /// At x, up to y or over a range of y.
                    func standing() -> (x: Double, y: Double, base: Double?, end: Double?)? {
                        guard let x else { return nil }
                        if let y { return (x.value, y.value, nil, nil) }
                        if let range { return (x.value, range.1.value, range.0.value, nil) }
                        return nil
                    }
                    switch node.component {
                    case "BarMark":
                        let named: Bool = if let y, case .text? = Plots.datum(y.symbol.arguments["value"]) { true } else { false }
                        if named || noY {
                            // Along x: in a name's row down y, else across the whole plot.
                            kind = .row
                            yInPlot = noY
                            let at = y?.value ?? 1
                            if let x {
                                point = (x.value, at, nil, nil)
                            } else if let across {
                                point = (across.1.value, at, across.0.value, nil)
                                span = true
                            } else {
                                continue
                            }
                        } else if noX {
                            // Up y across the whole plot.
                            kind = .bar
                            xInPlot = true
                            if let y {
                                point = (0, y.value, nil, nil)
                            } else if let range {
                                point = (0, range.1.value, range.0.value, nil)
                                span = true
                            } else {
                                continue
                            }
                        } else {
                            kind = .bar
                            guard let at = standing() else { continue }
                            point = at
                            point.end = bin
                            span = at.base != nil
                            if bin == nil, let x, x.symbol.arguments["unit"] == nil,
                                case .number? = Plots.datum(x.symbol.arguments["value"])
                            {
                                centered = true
                            }
                        }
                    case "LineMark", "AreaMark":
                        if node.component == "AreaMark", let across, let y {
                            // Along x from each start to its end, up y: its ends rounded on the way up and its
                            // starts on the way back.
                            (kind, point) = (.band, (across.0.value, y.value, y.value, across.1.value))
                        } else {
                            kind = node.component == "LineMark" ? .line : .area
                            guard let at = standing() else { continue }
                            point = at
                        }
                    case EngineFunctions.curve:
                        // A function plot's curve by a parameter, its points in the order of `t`.
                        kind = .curve
                        guard let at = standing() else { continue }
                        point = at
                    case "PointMark":
                        kind = .point
                        if noY, let x {
                            (point, yInPlot) = ((x.value, 0.5, nil, nil), true)
                        } else if noX, let y {
                            (point, xInPlot) = ((0.5, y.value, nil, nil), true)
                        } else {
                            guard let at = standing() else { continue }
                            point = at
                        }
                    case "RectangleMark":
                        kind = .rect
                        // From xStart to xEnd, else a unit along from x, else at x as wide as written, else the
                        // plot's whole width; so up y, else the plot's whole height.
                        if let across {
                            point = (across.0.value, 0, nil, across.1.value)
                        } else if let x {
                            let unit = ChartValues.calendarComponent(x.symbol.arguments["unit"])
                            point = (x.value, 0, nil, x.value + (unit.map(Self.length(of:)) ?? 0))
                        } else {
                            (point, xInPlot) = ((0, 0, nil, 1), true)
                        }
                        if let range {
                            (point.base, point.y) = (range.0.value, range.1.value)
                        } else if let y {
                            (point.base, point.y) = (y.value, y.value)
                        } else {
                            (point.base, point.y, yInPlot) = (0, 1, true)
                        }
                    case "RuleMark":
                        if let x {
                            if let range {
                                (kind, point) = (.spans, (x.value, range.1.value, range.0.value, nil))
                            } else {
                                // Up the whole plot, needing nothing of y: alone, no y axis, as Swift Charts draws it.
                                (kind, point, yInPlot) = (.marks, (x.value, 0, nil, nil), true)
                            }
                        } else if let across {
                            // Along x, at y or across the plot's middle: a rectangle a line's width high.
                            let at = y?.value ?? 0.5
                            (kind, point, yInPlot, ruleHeight) = (.rect, (across.0.value, at, at, across.1.value), y == nil, 2)
                        } else if let range {
                            (kind, point, xInPlot) = (.spans, (0.5, range.1.value, range.0.value, nil), true)
                        } else if let y {
                            (kind, point) = (.levels, (0, y.value, nil, nil))
                        } else {
                            continue
                        }
                    default: continue
                    }
                    let style = node.modifiers.first { $0.name == "foregroundStyle" }
                    let shade = shades.flatMap { shades in EngineShades.level(style).map(shades.shade) }
                    let series: String =
                        if let shade {
                            "·shade \(shade)"
                        } else if let name = Self.by(style) {
                            name
                        } else if case .symbol(let named)? = node.arguments["series"] {
                            ChartValues.string(named.arguments["value"]) ?? ""
                        } else { "" }
                    let symbolModifier = node.modifiers.last { $0.name == "symbol" }
                    let shapeBy = Self.by(symbolModifier)
                    if let shapeBy, !shapes.contains(shapeBy) { shapes.append(shapeBy) }
                    // Marks drawn alike go in one layer; points, bars, rules and rectangles styled apart
                    // each in their own, as Swift Charts styles each mark (lines and areas run through a
                    // series' points whatever they're styled, a series for each shape too).
                    // `.symbol { … }`: that view at each point, over the chart (`EngineAnnotation`), not the mark's
                    // own shape. Each mark's view is its own nodes, so it doesn't part marks into layers.
                    let symbolView = symbolModifier?.content["content"] != nil
                    var key = LayerKey(kind: kind, series: series, maskOf: maskOf, plotted: fromPlot)
                    if kind != .line && kind != .area {
                        key.styles = node.modifiers.filter { Self.styling.contains($0.name) && !Self.isSymbolView($0) }
                        if kind == .rect || kind == .bar { key.size = [node.arguments["width"], node.arguments["height"]] }
                        // Rules along x apart from rectangles; marks across the plot apart from those on its scale.
                        key.size += [
                            .string(node.component), .bool(xInPlot), .bool(yInPlot), .bool(centered), .bool(symbolView),
                        ]
                    } else {
                        // A line, an area, for each shape and each line style by a value.
                        key.styles = node.modifiers.filter {
                            ($0.name == "symbol" && !Self.isSymbolView($0))
                                || ($0.name == "lineStyle" && Self.by($0) != nil)
                        }
                    }
                    let dashBy = Self.by(node.modifiers.last { $0.name == "lineStyle" })
                    if let dashBy, !dashes.contains(dashBy) { dashes.append(dashBy) }
                    let sizeBy = Self.sized(node.modifiers.last { $0.name == "symbolSize" })
                    if case .name(let name)? = sizeBy, !sizeNames.contains(name) { sizeNames.append(name) }
                    if case .number(let number)? = sizeBy { (sizeMost, sizeLeast) = (max(sizeMost, number), min(sizeLeast, number)) }
                    let place: Int
                    if let known = places[key] {
                        place = known
                    } else {
                        place = layers.count
                        places[key] = place
                        var layer = Drawn.Layer(kind: kind, name: series)
                        layer.styled = Self.by(style) != nil && shade == nil
                        layer.plotted = fromPlot
                        layer.binned = bin != nil
                        layer.unit = x.flatMap { ChartValues.calendarComponent($0.symbol.arguments["unit"]) }
                        layer.label = (y ?? range?.1).flatMap { ChartValues.string($0.symbol.arguments["label"]) } ?? ""
                        layer.color =
                            style.flatMap { Self.markColor($0.arguments["style"], ink: axes.ink) }
                            ?? shade.flatMap { shades?.color($0) }
                        if layer.color == nil, let written = style?.arguments["style"], ChartValues.shapeStyle(written) != nil { layer.style = written }
                        layer.alignsWithPlot = node.modifiers.last { $0.name == "alignsMarkStylesWithPlotArea" }
                            .map { $0.arguments["aligns"]?.isTruthy ?? true } ?? false
                        layer.opacity = node.modifiers.last { $0.name == "opacity" }.flatMap { $0.arguments["value"]?.number }
                        // A point whose symbol is a view is that view alone (iOS 27, measured).
                        if symbolView, kind == .point { layer.opacity = 0 }
                        layer.lineStyle = node.modifiers.last { $0.name == "lineStyle" }.flatMap { ChartValues.strokeStyle($0.arguments["style"]) }
                        // A bar along x in a row is as thick as `height:` says, its `width:` not read (iOS 27, measured).
                        layer.barWidth = Self.barWidth(node.arguments[kind == .row ? "height" : "width"])
                        // A share of a band, at a number with no band to take it of, is none, as a rectangle's (iOS 27,
                        // measured: `width: .ratio(0.5)` on bars at numbers draws nothing).
                        if kind == .bar, case .ratio? = layer.barWidth, let x, x.symbol.arguments["unit"] == nil,
                            case .number? = Plots.datum(x.symbol.arguments["value"])
                        {
                            layer.barWidth = .fixed(0)
                        }
                        layer.cornerRadius = node.modifiers.last { $0.name == "cornerRadius" }
                            .flatMap { ChartValues.number($0.arguments["radius"]) }.map(Double.init)
                        layer.curve = node.modifiers.last { $0.name == "interpolationMethod" }.flatMap { Self.curve($0.arguments["method"]) }
                        layer.symbolSize = node.modifiers.last { $0.name == "symbolSize" }
                            .flatMap { ChartValues.number($0.arguments["size"]) }.map(Double.init)
                        if case .symbol(let stacking)? = node.arguments["stacking"] { (layer.unstacked, layer.stacking) = (stacking.name == "unstacked", stacking.name) }
                        layer.dash = dashBy.map { axes.lineStylePlace(of: $0, seen: dashes) }
                        // `chartLineStyleScale`: the value's stroke, in place of the dashes in turn.
                        if let dashBy, let style = axes.lineStyle(of: dashBy, seen: dashes) {
                            (layer.lineStyle, layer.dash) = (style, nil)
                        }
                        layer.sizeBy = sizeBy
                        if let shapeBy {
                            layer.symbol = axes.symbol(of: shapeBy, seen: shapes)
                        } else if case .symbol(let shape)? = symbolModifier?.arguments["symbol"] {
                            if shape.name == "strokeBorder", case .symbol(let base)? = shape.arguments["self"] {
                                layer.symbol = PointSymbol(rawValue: base.name)
                                layer.border = shape.arguments["lineWidth"]?.number ?? 1
                            } else {
                                layer.symbol = PointSymbol(rawValue: shape.name)
                            }
                        }
                        layer.side = Self.by(node.modifiers.last { $0.name == "position" })
                        Self.place(&layer, node.modifiers)
                        // Side by side, bars share the width one would have whatever width is written, as Swift
                        // Charts' do (iOS 27, measured: `width: .fixed(30)` beside two others is a third of 8).
                        if layer.side != nil { layer.barWidth = nil }
                        if let side = layer.side, !sides.contains(side) { sides.append(side) }
                        (layer.xInPlot, layer.yInPlot, layer.span, layer.centered) = (xInPlot, yInPlot, span, centered)
                        // Across the whole plot the way it isn't plotted.
                        if xInPlot || yInPlot, kind == .bar || kind == .row { layer.barWidth = .ratio(1) }
                        // A rule along x as thick as its `lineStyle` says (Swift Charts' own 2 where none is written).
                        if let ruleHeight { (layer.rectHeight, layer.rule) = (layer.lineStyle.map { Double($0.lineWidth) } ?? ruleHeight, true) }
                        if kind == .rect, ruleHeight == nil {
                            // At a name, its share of the name's band (0.7, as a bar's); at a value, as wide (high) as
                            // written, else Swift Charts' own; at a calendar unit, its share of it.
                            let width = ChartValues.markSize(node.arguments["width"])
                            let height = ChartValues.markSize(node.arguments["height"])
                            if Self.named(x) {
                                layer.rectBandWidth = width ?? .ratio(0.7)
                            } else if point.end == point.x, !xInPlot {
                                layer.rectWidth = Self.rectSide(width)
                            } else if across == nil, !xInPlot, let width = width ?? (fromPlot ? nil : .ratio(0.7)) {
                                // At a unit, as a bar there: 0.7 of its band unless a plot's (iOS 27, measured).
                                layer.rectBandWidth = width
                            }
                            if Self.named(y) {
                                layer.rectBandHeight = height ?? .ratio(0.7)
                            } else if point.base == point.y, !yInPlot {
                                layer.rectHeight = Self.rectSide(height)
                            }
                        }
                        (layer.id, layer.maskOf) = (place, maskOf)
                        let sizeModifier = node.modifiers.last { $0.name == "symbolSize" }
                        let namedSize: Bool = if case .name? = Self.sized(sizeModifier) { true } else { false }
                        let partings = [style, symbolModifier, node.modifiers.last { $0.name == "lineStyle" }, namedSize ? sizeModifier : nil]
                            .compactMap { $0 }.filter { Self.by($0) != nil }
                        if let parting = partings.first, case .symbol(let by)? = parting.arguments["by"] {
                            layer.spokenSeries = Self.by(parting)
                            // Parted more than one way, its series are just "series" (iOS 27, measured).
                            layer.seriesLabel = partings.count > 1 ? "series" : ChartValues.string(by.arguments["label"]) ?? ""
                        }
                        if case .number(let size)? = Self.sized(sizeModifier) { layer.spokenSize = size }
                        layers.append(layer)
                        pairs.append([])
                        speeches.append([])
                        sequences.append([])
                    }
                    pairs[place].append(point)
                    speeches[place].append(Self.speech(node.modifiers))
                    sequences[place].append(written)
                    written += 1
                    for modifier in node.modifiers where modifier.name == "mask" { walk(modifier.content["content"] ?? [], maskOf: place) }
                }
            }
            walk(marks)
            for index in layers.indices {
                // Sized by a value: its share of the most, as Swift Charts' scale.
                switch layers[index].sizeBy {
                case .number(let number)?:
                    layers[index].symbolSize = Self.size(number, least: sizeLeast, most: sizeMost, axes: axes)
                case .name(let name)?:
                    let share = Self.sizeShare(name, sizeNames, axes)
                    layers[index].symbolSize = axes.size(of: name) ?? Self.largestSymbol * share
                case nil: break
                }
                if let side = layers[index].side, let place = sides.firstIndex(of: side) {
                    layers[index].group = .init(index: place, count: sides.count)
                }
                // A band goes up y; a curve as it came; everything else along x.
                let order =
                    layers[index].kind == .curve
                    ? Array(pairs[index].indices)
                    : pairs[index].indices.sorted { a, b in
                        let (one, other) = (pairs[index][a], pairs[index][b])
                        return layers[index].kind == .band ? one.y < other.y : one.x < other.x
                    }
                let sorted = order.map { pairs[index][$0] }
                if speeches[index].contains(where: { $0 != nil }) { layers[index].speech = order.map { speeches[index][$0] } }
                layers[index].sequence = order.map { sequences[index][$0] }
                layers[index].x = sorted.map(\.x)
                layers[index].y = sorted.map(\.y)
                if sorted.contains(where: { $0.base != nil }) { layers[index].base = sorted.map { $0.base ?? 0 } }
                if layers[index].kind == .rect || layers[index].kind == .band || layers[index].binned {
                    layers[index].ends = sorted.map { $0.end ?? $0.x }
                }
            }
            if !categories.isEmpty {
                for index in layers.indices {
                    layers[index].banded = true
                    // Swift Charts' bars take 0.7 of their band (iOS 27, measured); other marks stand in its middle.
                    switch layers[index].kind {
                    case .bar: layers[index].barWidth = layers[index].barWidth ?? .ratio(0.7)
                    case .line, .area, .point, .marks, .spans: layers[index].x = layers[index].x.map { $0 + 0.5 }
                    case .rect: layers[index].ends = layers[index].ends.map { ends in zip(ends, layers[index].x).map { $0 == $1 ? $0 + 1 : $0 } }
                    case .levels, .row, .band, .curve: break
                    }
                }
            }
            if !rows.isEmpty {
                // Each row's bar stands in it from its top, the first row the top one; Swift Charts' bars
                // take 0.7 of what's under the name (iOS 27, measured), and so do rectangles at a name.
                for index in layers.indices {
                    layers[index].y = layers[index].y.map { Double(rows.count) - $0 }
                    if layers[index].kind == .row { layers[index].barWidth = layers[index].barWidth ?? .ratio(0.7) }
                    if layers[index].rectBandHeight != nil { layers[index].base = layers[index].y.map { $0 - 1 } }
                }
            }
            // Centered bars' slot: the least step between any of them, else 1.
            let numbers = Set(layers.filter(\.centered).flatMap(\.x)).sorted()
            let least = zip(numbers.dropFirst(), numbers).map { $0 - $1 }.min() ?? 1
            for index in layers.indices where layers[index].centered { layers[index].step = least }
            // Bars one by one at a unit take 0.7 of its band, as at a name (iOS 27, measured); a plot's are 8 points.
            for index in layers.indices
            where (layers[index].inUnitBands || layers[index].binned) && layers[index].kind == .bar {
                layers[index].barWidth = layers[index].barWidth ?? .ratio(0.7)
            }
            var drawn = Drawn(layers: layers, categories: categories, rows: rows)
            drawn.stack()
            return drawn
        }

        /// What a mark goes in a layer by: its kind and series, and how it's styled where that parts it.
        struct LayerKey: Hashable {
            var kind: Drawn.Layer.Kind
            var series: String
            var maskOf: Int?
            var styles: [ChartModifier] = []
            var size: [ChartValue?] = []
            var plotted = false
        }

        /// Whether a modifier is `.symbol { … }`, a view for a symbol.
        static func isSymbolView(_ modifier: ChartModifier) -> Bool {
            modifier.name == "symbol" && modifier.content["content"] != nil
        }

        /// The modifiers that style a mark apart from others of its kind and series.
        static let styling: Set<String> = [
            "foregroundStyle", "opacity", "symbolSize", "cornerRadius", "lineStyle", "symbol", "position",
            "offset", "zIndex", "shadow", "blur", "clipShape", "alignsMarkStylesWithPlotArea", "mask", "joined",
            "blendMode",
        ]

        /// A mark's `offset`, `clipShape`, `zIndex`, `shadow` and `blur`: moved on screen, x right and y
        /// down; a rectangle's edges moved, its start the top (iOS 27, measured: `offset(yStart: 10,
        /// yEnd: -10)` takes 10 off its top and its bottom).
        static func place(_ layer: inout Drawn.Layer, _ modifiers: [ChartModifier]) {
            for modifier in modifiers {
                let number = { (name: String) in ChartValues.number(modifier.arguments[name]).map(Double.init) }
                switch modifier.name {
                case "offset":
                    if case .symbol(let size)? = modifier.arguments["offset"] {
                        layer.offset.width += ChartValues.number(size.arguments["width"]).map(Double.init) ?? 0
                        layer.offset.height += ChartValues.number(size.arguments["height"]).map(Double.init) ?? 0
                        continue
                    }
                    layer.offset.width += number("x") ?? 0
                    layer.offset.height += number("y") ?? 0
                    layer.edges.left += number("xStart") ?? 0
                    layer.edges.right += number("xEnd") ?? 0
                    layer.edges.top += number("yStart") ?? 0
                    layer.edges.bottom += number("yEnd") ?? 0
                case "zIndex": layer.zIndex = modifier.arguments["value"]?.number ?? 0
                case "clipShape": layer.clip = clip(modifier.arguments["shape"])
                case "joined":
                    layer.join = .init(outset: number("outset") ?? 1.5, cornerRadius: number("cornerRadius") ?? 5)
                case "blur": layer.blur = number("radius")
                case "blendMode": layer.blend = cgBlendMode(modifier.arguments["mode"])
                case "shadow":
                    layer.shadow = .init(
                        color: ChartValues.color(modifier.arguments["color"]).map { ChartColor($0) }
                            ?? ChartColor.black.withAlphaComponent(0.33),
                        radius: number("radius") ?? 0,
                        x: number("x") ?? 0,
                        y: number("y") ?? 0
                    )
                default: break
                }
            }
        }

        /// A blend mode as Core Graphics draws it, SwiftUI's names; nil for `.normal`.
        static func cgBlendMode(_ value: ChartValue?) -> CGBlendMode? {
            guard case .symbol(let symbol)? = value else { return nil }
            let modes: [String: CGBlendMode] = [
                "multiply": .multiply, "screen": .screen, "overlay": .overlay, "darken": .darken, "lighten": .lighten,
                "colorDodge": .colorDodge, "colorBurn": .colorBurn, "softLight": .softLight, "hardLight": .hardLight,
                "difference": .difference, "exclusion": .exclusion, "hue": .hue, "saturation": .saturation,
                "color": .color, "luminosity": .luminosity, "sourceAtop": .sourceAtop,
                "destinationOver": .destinationOver, "destinationOut": .destinationOut, "plusDarker": .plusDarker,
                "plusLighter": .plusLighter,
            ]
            return modes[symbol.name]
        }

        /// What the card said VoiceOver says of a mark, where it did.
        static func speech(_ modifiers: [ChartModifier]) -> ChartSpeech? {
            var speech = ChartSpeech()
            for modifier in modifiers {
                switch modifier.name {
                case "accessibilityLabel": speech.label = ChartValues.string(modifier.arguments["label"])
                case "accessibilityValue": speech.value = ChartValues.string(modifier.arguments["value"])
                case "accessibilityHidden": speech.hidden = modifier.arguments["hidden"]?.isTruthy ?? true
                default: break
                }
            }
            return speech == ChartSpeech() ? nil : speech
        }

        #if canImport(UIKit) && !os(watchOS)
            /// The marks as VoiceOver goes through them, each where it stands along x (a bar at a period in its
            /// middle) with its own value, its series and whether it's stacked; marks the card hid left out.
            static func spoken(_ drawn: Drawn, dates: Bool) -> EngineChartView.Spoken {
                var items: [EngineChartView.Spoken.Item] = []
                for (order, layer) in drawn.layers.enumerated()
                where layer.maskOf == nil && layer.kind != .band {
                    // Points plotted one way only aren't read, as Swift Charts reads none (iOS 27, measured).
                    if layer.kind == .point, layer.xInPlot || layer.yInPlot { continue }
                    for index in layer.y.indices {
                        let speech = layer.speech?[index] ?? nil
                        if speech?.hidden == true { continue }
                        let level = layer.kind == .levels
                        // A bar at a period read where it starts, a lone one at its middle (iOS 27, measured).
                        let x =
                            level || index >= layer.x.count
                            ? 0 : layer.x[index] + (layer.periods && layer.x.count == 1 ? layer.slot / 2 : 0)
                        let base = layer.base.flatMap { index < $0.count ? $0[index] : nil }
                        let end = layer.ends.flatMap { index < $0.count ? $0[index] : nil }
                        // Marks each read on their own, where they run or by their one value.
                        let y = layer.y[index]
                        typealias Form = EngineChartView.Spoken.Form
                        let form: Form? =
                            switch layer.kind {
                            case .row where !layer.yInPlot:
                                // In a named row: "Design 1 to 4", or "Mon", "4,200"; the row across the plot.
                                { () -> Form? in
                                    let row = drawn.rows.count - Int(y.rounded())
                                    guard drawn.rows.indices.contains(row) else { return nil }
                                    let band = EngineChartView.Spoken.Extent.values(y - 1, y)
                                    if layer.span, let base {
                                        return Form(
                                            label: [.text(drawn.rows[row] + " "), .x(base), .text(" to "), .x(x)],
                                            y: band
                                        )
                                    }
                                    return Form(
                                        label: [.text(drawn.rows[row])],
                                        value: [.x(layer.values?[index] ?? x)],
                                        y: band
                                    )
                                }()
                            case .row:
                                layer.span
                                    ? base.map { Form(label: [.x($0), .text(" to "), .x(x)], x: .values($0, x)) }
                                    : Form(value: [.x(layer.values?[index] ?? x)])
                            case .rect where layer.rule:
                                end.map {
                                    Form(
                                        label: [.x(x), .text(" to "), .x($0)],
                                        value: layer.yInPlot ? [] : [.y(y)],
                                        x: .values(x, $0),
                                        y: .line(layer.yInPlot ? nil : y)
                                    )
                                }
                            case .rect where layer.xInPlot || layer.yInPlot:
                                // Across the plot one way or both: by its one value, or from and to up y.
                                if layer.xInPlot, layer.yInPlot {
                                    Form()
                                } else if layer.yInPlot {
                                    Form(value: [.x(x)], x: .points(x, size: layer.rectWidth ?? Self.rectangleSide))
                                } else if let base, base != y {
                                    Form(label: [.y(base), .text(" to "), .y(y)], y: .values(base, y))
                                } else {
                                    Form(value: [.y(y)], y: .points(y, size: layer.rectHeight ?? Self.rectangleSide))
                                }
                            case .spans:
                                base.map {
                                    Form(
                                        label: [.y($0), .text(" to "), .y(y)],
                                        value: layer.xInPlot ? [] : [.x(x)],
                                        x: .line(layer.xInPlot ? nil : x),
                                        y: .values($0, y)
                                    )
                                }
                            case .bar where layer.xInPlot:
                                layer.span
                                    ? base.map { Form(label: [.y($0), .text(" to "), .y(y)], y: .values($0, y)) }
                                    : Form(value: [.y(layer.values?[index] ?? y)], y: .values(base ?? 0, y))
                            default: nil
                            }
                        // Rows are read only by their bars from and to; marks across the plot only as above.
                        if form == nil, layer.kind == .row || layer.xInPlot { continue }
                        items.append(
                            .init(
                                x: x,
                                y: layer.values?[index] ?? y,
                                series: layer.spokenSeries,
                                noun: layer.seriesLabel,
                                stacked: layer.values != nil,
                                level: level,
                                order: order,
                                speech: speech,
                                scattered: layer.kind == .point,
                                size: layer.spokenSize,
                                base: layer.values == nil && form == nil && (layer.kind == .bar || layer.kind == .area)
                                    ? base : nil,
                                bar: layer.kind == .bar,
                                unstacked: layer.stacking == "unstacked",
                                form: form,
                                written: index < layer.sequence.count ? layer.sequence[index] : order * 100_000 + index
                            )
                        )
                    }
                }
                // Read over where the marks are read, rounded out to their bars' unit.
                let along = items.filter { !$0.level && $0.form == nil }.map(\.x)
                return .init(
                    items: items,
                    categories: drawn.categories,
                    dates: dates && drawn.categories.isEmpty,
                    reach: along.min().map { [$0, along.max()!] },
                    unit: drawn.layers.first { $0.periods }?.unit
                )
            }
        #endif

        /// How far down a hierarchical style is (`.primary` 0 to `.quaternary` 3), and any opacity laid on it.
        static func hierarchy(_ style: ChartValue?) -> (level: Int, opacity: Double)? {
            guard case .symbol(let symbol)? = style else { return nil }
            if symbol.name == "opacity" {
                guard let inner = hierarchy(symbol.arguments["self"]) else { return nil }
                return (inner.level, inner.opacity * (symbol.arguments["opacity"]?.number ?? 1))
            }
            guard symbol.arguments["self"] == nil,
                let level = ["primary": 0, "secondary": 1, "tertiary": 2, "quaternary": 3][symbol.name]
            else { return nil }
            return (level, 1)
        }

        /// A mark's style, or a grid line's or a tick's, as Swift Charts draws it: a hierarchical one (`.secondary`,
        /// `.tertiary`…) a level of the card's text's colors where it reads on a background or a field (`ink`), else a
        /// share of the marks' own color, the accent (iOS 27, measured: on indigo a `.secondary` rule the second level;
        /// on the plain panel 1, 0.5, 0.25 and 0.18 of the accent), with its opacity (`.secondary.opacity(0.5)` a
        /// quarter); a color as it is. `.quaternary` on a background, not measured, the third level.
        static func markColor(_ style: ChartValue?, ink: [Color]?) -> Color? {
            guard let (level, opacity) = hierarchy(style) else { return ChartValues.color(style) }
            if let ink, !ink.isEmpty { return ink[min(level, ink.count - 1)].opacity(opacity) }
            return Color.accentColor.opacity([1, 0.5, 0.25, 0.18][level] * opacity)
        }

        /// The color of marks that don't say theirs, as Swift Charts': the card's text's first level where it reads on
        /// a background or a field (iOS 27, measured: white bars on indigo, not its tint), else the accent (`.tint`
        /// written on the chart doesn't change it).
        static func markColor(ink: [Color]?) -> Color { ink?.first ?? .accentColor }

        /// Whether an axis's values are chosen for it, as without `chartXAxis { … }` or with an `AxisMarks` that
        /// writes none of its own (`.automatic`): then its scale reaches out to them.
        static func choosesValues(_ nodes: [ChartNode]?) -> Bool {
            let marks = (nodes ?? []).filter { $0.component == "AxisMarks" }
            return marks.isEmpty
                || marks.contains { node in
                    switch ChartValues.axisValues(node.arguments["values"]) {
                    case nil, .automatic?: true
                    default: false
                    }
                }
        }

        /// The numbers an axis's `AxisMarks(values: [...])` list.
        static func listedValues(_ nodes: [ChartNode]?) -> [Double] {
            (nodes ?? []).filter { $0.component == "AxisMarks" }.flatMap { node -> [Double] in
                if case .listed(let values)? = ChartValues.axisValues(node.arguments["values"]) { values } else { [] }
            }
        }

        /// `chartXScale(type:)` other than linear, on numbers along x of a chart that doesn't scroll.
        var xWarp: ScaleWarp? {
            guard axes.scroll?.contains(.horizontal) != true, ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"]) == .numbers
            else { return nil }
            return axes.xWarp
        }

        /// Whether x reads dates: unless its marks plot numbers there.
        var xDates: Bool { ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"]).map { $0 == .dates } ?? true }

        /// The shape `clipShape(_:)` names, as the engine draws it.
        static func clip(_ value: ChartValue?) -> MarkClip? {
            guard case .symbol(let shape)? = value else { return nil }
            switch shape.name {
            case "Rectangle", "rect", "RoundedRectangle":
                return .rectangle(cornerRadius: ChartValues.number(shape.arguments["cornerRadius"]).map(Double.init) ?? 0)
            case "Circle", "circle": return .circle
            case "Ellipse", "ellipse": return .ellipse
            case "Capsule", "capsule": return .capsule
            case "UnevenRoundedRectangle":
                // Each corner by its own radius, or by `cornerRadii: RectangleCornerRadii(topLeading:…)`.
                let radii: [String: ChartValue] =
                    if case .symbol(let given)? = shape.arguments["cornerRadii"] { given.arguments } else { [:] }
                func radius(_ corner: String) -> Double {
                    (ChartValues.number(shape.arguments[corner + "Radius"]) ?? ChartValues.number(radii[corner])).map(Double.init)
                        ?? 0
                }
                return .corners(
                    topLeading: radius("topLeading"),
                    bottomLeading: radius("bottomLeading"),
                    bottomTrailing: radius("bottomTrailing"),
                    topTrailing: radius("topTrailing")
                )
            default: return nil
            }
        }

        /// A point's area sized by a number: its share of the most, as Swift Charts' own scale; with
        /// `chartSymbolSizeScale(range:)`, from the range's low at the least (or the domain's low) to its high
        /// at the most (iOS 27, measured: 10, 50 and 100 over 20...400 are 20, 189 and 400).
        static func size(_ value: Double, least: Double, most: Double, axes: ChartAxes) -> Double {
            guard let range = axes.sizeRange else { return most > 0 ? largestSymbol * max(value, 0) / most : largestSymbol }
            let domain = axes.sizeDomain ?? least...most
            let share = domain.upperBound > domain.lowerBound ? (value - domain.lowerBound) / (domain.upperBound - domain.lowerBound) : 1
            return range.lowerBound + min(max(share, 0), 1) * (range.upperBound - range.lowerBound)
        }

        /// What `symbolSize(by:)` sizes a mark by: a number, its share of the most; a name, its place.
        enum Sized: Equatable {
            case number(Double)
            case name(String)
        }

        static func sized(_ modifier: ChartModifier?) -> Sized? {
            guard case .symbol(let by)? = modifier?.arguments["by"] else { return nil }
            switch Plots.datum(by.arguments["value"]) {
            case .number(let number)?: return .number(number)
            case .text(let name)?: return .name(name)
            default: return nil
            }
        }

        /// The largest point `symbolSize(by:)` draws, in square points: Swift Charts' (iOS 27, measured: 38.8
        /// points across at the most of the values, none at 0 or the first name).
        static let largestSymbol = Double(ChartTables.largestSymbol)

        /// The lines `lineStyle(by:)` draws its values in, in turn: Swift Charts' (iOS 27, measured).
        static let dashes: [[CGFloat]?] = [nil, [4, 4], [8, 4], [2, 4, 8, 4], [0, 3]]

        /// The value a `…(by:)` modifier plots, as a name.
        static func by(_ modifier: ChartModifier?) -> String? {
            guard case .symbol(let by)? = modifier?.arguments["by"] else { return nil }
            return ChartValues.string(by.arguments["value"]) ?? Plots.datum(by.arguments["value"]).map { "\($0)" }
        }

        /// What's kept at the top of each row for its name, as Swift Charts keeps it (iOS 27, measured: 17.8 points).
        static let rowLabel = 17.8

        /// A rectangle's side at a value where none is written: Swift Charts' 8 points (iOS 27, measured).
        static let rectangleSide = 8.0

        /// `interpolationMethod(.catmullRom)`, as the engine draws it.
        static func curve(_ value: ChartValue?) -> Curve? {
            guard case .symbol(let method)? = value else { return nil }
            switch method.name {
            case "linear": return .linear
            case "catmullRom": return .catmullRom(alpha: ChartValues.number(method.arguments["alpha"]).map(Double.init) ?? 0.5)
            case "cardinal": return .cardinal(tension: ChartValues.number(method.arguments["tension"]).map(Double.init) ?? 0)
            case "monotone": return .monotone
            case "stepStart": return .stepStart
            case "stepCenter": return .stepCenter
            case "stepEnd": return .stepEnd
            default: return nil
            }
        }

        /// Where marks of numbers along x reach, rounded out from 0 as the scale is (0 to 6 for 2 to 6); nil where
        /// they're none, or not numbers.
        static func numbersAround(_ marks: [ChartNode], axes: ChartAxes) -> ClosedRange<Double>? {
            guard !marks.isEmpty, ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"]) == .numbers else {
                return nil
            }
            var times: [ChartValue: Double] = [:]
            guard let reach = drawn(marks, times: &times, axes: axes).reach else { return nil }
            let (low, high) = (min(reach.0, 0), max(reach.1, 0))
            let step = AxisTicks.automatic(low, high)
            let (first, last) = ((low / step).rounded(.down) * step, (high / step).rounded(.up) * step)
            return first < last ? first...last : nil
        }

        /// Whether a mark's value is a name: its band's, along x or down y.
        static func named(_ value: (value: Double, symbol: ChartSymbol)?) -> Bool {
            if let value, case .text? = Plots.datum(value.symbol.arguments["value"]) { return true }
            return false
        }

        /// A rectangle's width (height) at a value: as written, Swift Charts' 8 points by default; a share of a band,
        /// with no band to take it of, none (iOS 27, measured: `width: .ratio(0.5)` on numbers draws nothing).
        static func rectSide(_ size: TileDrawing.BarWidth?) -> Double {
            switch size {
            case .fixed(let points)?: points
            case .ratio?, .inset?: 0
            case .automatic?, nil: rectangleSide
            }
        }

        /// `BarMark(width:)`: `.fixed(8)`, `.ratio(0.6)`, `.inset(4)`, a number of points; nil for automatic.
        static func barWidth(_ value: ChartValue?) -> TileDrawing.BarWidth? { ChartValues.markSize(value) }

        /// The calendar unit a swipe settles on: the bars', else by how much shows, as Health's: an hour
        /// for a day, a day for a week or a month, a week for half a year, a month past that.
        static func snap(_ drawn: Drawn, visible: Double) -> Calendar.Component {
            if !drawn.line, let unit = drawn.unit { return unit }
            let day = 86_400.0
            if visible <= day * 1.5 { return .hour }
            if visible <= day * 35 { return .day }
            if visible <= day * 200 { return .weekOfYear }
            return .month
        }

        final class Coordinator {
            #if canImport(UIKit) && !os(watchOS)
                var chart: EngineChartView?
                /// Changing how much shows: the chart going, and until when the new one waits for the
                /// card's points at its grain. What comes meanwhile waits for it.
                var switching: (previous: EngineChartView, opening: Double?)?
            #endif
            /// What its function plots gave last time.
            let functions = EngineFunctions.Cache()
            /// The card's axes (`chartXAxis { … }`, `chartYAxis { … }`) as the chart last took them.
            var written: (x: [ChartNode]?, y: [ChartNode]?) = (nil, nil)
            /// Whether x reads numbers, which its scroll position is then.
            var numbers = false
            /// How near two places count as one: a thousandth of a point's worth of what shows.
            var near = 1.0
            var visible: Double?
            var drawn: Drawn?
            var extent = (0.0, 0.0)
            /// The position the chart last told the card, so the card's own setting is told apart.
            var told: Double?
            var telling = false
            /// What was lately written into the card's position. The card's views are evaluated with its
            /// state as it was a moment ago, so an update can bring any of these back a frame or more
            /// after the chart has scrolled on; only a position none of them is the card's own setting.
            var wrote: [Double] = []
            var times: [ChartValue: Double] = [:]
            var colors: [Color: ChartColor] = [:]
            /// The same at 0.3, for ranges.
            /// Where the chart shows from as it scrolls, when it was last told the card, and whether a
            /// telling waits.
            var showing: Double?
            var toldAt: CFTimeInterval = 0
            var waiting = false
            /// The position the last update came with: the card sets one only by changing it.
            var asked: Double?

            func write(_ position: Double) {
                wrote.append(position)
                if wrote.count > 64 { wrote.removeFirst(wrote.count - 64) }
            }

            /// Whether `position` is the card's own setting, not one written by the chart coming back.
            func setsOwn(_ position: Double?) -> Bool {
                defer { asked = position }
                guard let position, asked.map({ abs($0 - position) > near }) ?? true else { return false }
                return !wrote.contains { abs($0 - position) <= near }
            }
        }

        /// The chart drawn `size` big as it opens, in the traits SwiftUI draws with there, where WidgetKit draws it (a
        /// widget, a Live Activity) or off iOS: its layers as SwiftUI's paths, words and styles (`EngineDrawing`); a
        /// scrolling one what it shows where it opens (`chartScrollPosition`), as on screen; where its marks stand told
        /// `place`, not its own.
        func drawing(size: CGSize, traits: StillTraits, place: EnginePlace) -> EngineDrawing? {
            guard size.width > 0, size.height > 0 else { return nil }
            // The same chart drawn again at once, as a widget is ten times over for each update: as it was drawn.
            let key = KeptDrawing.Key(
                marks: marks,
                axes: String(describing: axes),
                position: positionBinding()?.wrappedValue,
                width: size.width,
                height: size.height,
                traits: traits
            )
            if let kept = Self.drawings.first(where: { $0.key == key }) {
                (place.geometry, place.plot) = (kept.geometry, kept.plot)
                return kept.drawing
            }
            // Laid out as its view would be, without it: a fresh coordinator, as a chart made anew has.
            let shown = Coordinator()
            let (drawn, visible, first, last, _, opening) = prepared(shown)
            let setup = setup(drawn, visible: visible, extent: (first, last), opening: opening, shown)
            let scene = PlotScene.laidOut(setup, size: size, traits: traits.chart)
            if scene.scaled {
                let geometry = scene.geometry(offset: scene.offset)
                if place.geometry != geometry { place.geometry = geometry }
                let plot = CGRect(origin: CGPoint(x: geometry.left, y: geometry.top), size: geometry.plot)
                if place.plot != plot { place.plot = plot }
            }
            let drawing = EngineDrawing(scene)
            Self.drawings.insert(KeptDrawing(key: key, drawing: drawing, geometry: place.geometry, plot: place.plot), at: 0)
            Self.drawings = Array(Self.drawings.prefix(2))
            return drawing
        }

        /// A chart drawn, kept for its drawing again (`drawing(size:traits:place:)`): what it was drawn from, and where
        /// its marks stood.
        struct KeptDrawing {
            struct Key: Equatable {
                var marks: [ChartNode]
                var axes: String
                var position: ChartValue?
                var width, height: CGFloat
                var traits: StillTraits
            }
            var key: Key
            var drawing: EngineDrawing
            var geometry: PlotGeometry?
            var plot: CGRect?
        }

        /// The last two charts drawn (a Live Activity's Lock Screen's and its island's).
        private static var drawings: [KeptDrawing] = []

        /// What the card's marks draw, how far x reaches and how much of it shows at once, where the card asks it to
        /// show from and where it opens.
        private func prepared(
            _ shown: Coordinator
        ) -> (drawn: Drawn, visible: Double, first: Double, last: Double, asked: Double?, opening: Double?) {
            let read = Lab.started()
            // Function plots as the marks their values make, over the chart's x where they have no domain.
            let others = { self.marks.filter { !ChartFunction.holds($0) } }
            let (marks, functions) = EngineFunctions.expanded(
                self.marks,
                axes: axes,
                cache: shown.functions
            ) { Self.numbersAround(others(), axes: axes) }
            let drawn = Self.drawn(marks, times: &shown.times, axes: axes)
            Lab.note("drawn", since: read)
            var first = drawn.reach?.0 ?? functions?.lowerBound ?? Date().timeIntervalSince1970
            // Nothing along x, only levels: a stretch for them to cross.
            var last = drawn.reach?.1 ?? functions?.upperBound ?? (drawn.levelsOnly ? first + 1 : first)
            if let functions { (first, last) = (min(first, functions.lowerBound), max(last, functions.upperBound)) }
            // A domain sets where it starts, as Swift Charts': marks before it are left out of the scroll.
            if let dates = axes.xDates {
                first = dates.lowerBound.timeIntervalSince1970
                // Nothing drawn, only axes: the domain is all of it (the moment `first` began at would stretch it).
                last =
                    drawn.reach == nil && functions == nil
                    ? dates.upperBound.timeIntervalSince1970 : max(last, dates.upperBound.timeIntervalSince1970)
            }
            let scrolls = axes.scroll?.contains(.horizontal) == true
            // Names along x run from the first band's start to the last's end; nothing along x, the plot's width.
            if !drawn.categories.isEmpty { (first, last) = (0, Double(drawn.categories.count)) }
            if drawn.xInPlot { (first, last) = (0, 1) }
            // Numbers along x run, as Swift Charts' do, over the domain written, else from 0 out to its
            // round values each way (0 to 150 for points to 140, 0 to 6 for 1 to 5), as the y scale does.
            // On a warped scale, rounded as y's (`ScaleWarp.rounded`), a log's not out to 0, and laid out warped.
            if !scrolls, ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"]) == .numbers {
                let warp = xWarp
                if let domain = axes.xDomain {
                    (first, last) = (domain.lowerBound, domain.upperBound)
                } else if last > first || (first != 0 && warp != .log) {
                    // One value alone too, from 0 to it, unless the card leaves 0 out (`.automatic(includesZero: false)`).
                    if warp != .log, axes.xIncludesZero { (first, last) = (min(first, 0), max(last, 0)) }
                    func linear(_ low: Double, _ high: Double) -> (Double, Double) {
                        let step = AxisTicks.automatic(low, high)
                        return ((low / step).rounded(.down) * step, (high / step).rounded(.up) * step)
                    }
                    // Without an x axis, just what's shown, as y's (iOS 27, measured: 0 to 5, not 6); so too where
                    // every `AxisMarks` writes its values (listed, or a stride), as Swift Charts rounds out only
                    // to values it chooses (iOS 27, measured: bars at 0 to 5 with `values: [0, 2, 4]` reach 0 to 5,
                    // the end ones half out).
                    if !axes.xHidden, Self.choosesValues(axes.x) {
                        (first, last) = warp?.rounded(first, last, linear: linear) ?? linear(first, last)
                    }
                }
                // Values listed for the axis widen it to them, as y's.
                let listed = Self.listedValues(axes.x)
                if warp == nil, let low = listed.min(), let high = listed.max() {
                    (first, last) = (min(first, low), max(last, high))
                }
                if let warp { (first, last) = (warp.apply(first), warp.apply(last)) }
            }
            // Names show a little more than asked, as rows do (`yWindow`, `namesShown`).
            let visible =
                scrolls
                ? (axes.xVisible.map { Self.namesShown($0, of: drawn.categories.count) } ?? (last - first))
                : max(last - first, xWarp == nil ? 1 : .ulpOfOne)
            let position = positionBinding()
            let numbers = ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"]) == .numbers
            shown.numbers = numbers
            shown.near = scrolls ? max(visible * 1e-5, 1e-9) : 1
            let asked =
                numbers
                ? position?.wrappedValue.number : ChartValues.date(position?.wrappedValue)?.timeIntervalSince1970
            let opening =
                asked
                ?? {
                    switch Plots.datum(axes.xStart) {
                    case .date(let date)?: date.timeIntervalSince1970
                    case .number(let number)?: number
                    default: nil
                    }
                }()
            return (drawn, visible, first, last, asked, opening)
        }

        #if canImport(UIKit) && !os(watchOS)
            /// The chart in `container` as the card now has it: made the first time, else changed as the card changed.
            func update(_ container: UIView, _ shown: Coordinator, animated: Bool) {
                let took = Lab.started()
                defer { Lab.note("update", since: took) }
                Lab.mark("update")
                let (drawn, visible, first, last, asked, opening) = prepared(shown)
                if let switching = shown.switching {
                    (shown.visible, shown.drawn, shown.extent) = (visible, drawn, (first, last))
                    if drawn.fits { finishSwitch(from: switching.previous, in: container, shown, opening: opening) }
                    return
                }
                guard let old = shown.chart, shown.visible == visible else {
                    let previous = shown.chart
                    shown.visible = visible
                    shown.drawn = drawn
                    shown.extent = (first, last)
                    // Changing how much shows: where it opens follows Health's anchor (ScopeChange), on the next
                    // turn of the run loop, a frame of its own after the control that changed it.
                    guard let previous else {
                        install(
                            make(drawn, visible: visible, extent: (first, last), opening: opening, shown),
                            in: container
                        )
                        return
                    }
                    // The new chart comes in drawing the card's points at its own grain, as Health's does: it
                    // waits for them (the card loads them once the span has changed), half a second at most,
                    // and then comes in empty, filled when they come. Points that already fit it (a week's days
                    // after a month's) go on the next turn of the run loop, a frame of its own after the control
                    // that changed it.
                    // Where it opens is told the card at once, so it loads the points there.
                    shown.chart = nil
                    let wait = 0.5
                    let moved = Self.opening(after: previous, drawn: drawn, visible: visible)
                    shown.switching = (previous, moved ?? opening)
                    if let moved { tell(moved, shown) }
                    DispatchQueue.main.async {
                        guard shown.drawn?.fits == true else { return }
                        finishSwitch(from: previous, in: container, shown, opening: opening)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                        finishSwitch(from: previous, in: container, shown, opening: opening)
                    }
                    return
                }
                // Scrolling along y follows the room the chart has (`ChartView.scrolled`).
                if old.yWindow != yWindow(drawn) { old.yWindow = yWindow(drawn) }
                if shown.drawn != drawn {
                    shown.drawn = drawn
                    // As the marks now are: a chart made before any came (a card's still loading) lays them out once they do.
                    lay(old, drawn)
                    old.replace(layers(drawn, shown, extent: (first, last)), from: first, to: last)
                    let dates = xDates
                    old.speak = { Self.spoken(drawn, dates: dates) }
                }
                // The card's axes as it changes them (values it works out from what shows, `AxisMarks(values:
                // ticks)`): y's lines and values are the ones it lists now as the scale moves to its domain, at once
                // where the domain stays; x's drawn again.
                let follows = drawn.rows.isEmpty && !drawn.yInPlot
                if shown.written.x != axes.x || shown.written.y != axes.y {
                    let fresh = setup(
                        drawn,
                        visible: visible,
                        extent: (first, last),
                        opening: opening,
                        shown,
                        withLayers: false
                    )
                    if shown.written.x != axes.x { old.setXAxes(fresh.xAxes) }
                    if shown.written.y != axes.y {
                        old.setYAxes(fresh.yAxes, rescale: !follows || old.yDomain == axes.yDomain)
                    }
                    shown.written = (axes.x, axes.y)
                }
                // The card's y domain as it changes it, animated as the change is (rows, and marks across the plot's
                // height, keep theirs).
                if follows {
                    old.setYDomain(axes.yDomain, animated: animated)
                }
                // And where a swipe rests.
                if old.scrollTarget != axes.scrollTarget { old.scrollTarget = axes.scrollTarget }
                // The card set where it shows: the chart goes there. What the chart wrote itself comes back
                // a frame or more later, when it has scrolled on; that isn't the card asking.
                if shown.setsOwn(asked), let asked {
                    shown.told = asked
                    shown.write(asked)
                    old.scroll(to: asked)
                }
            }

            /// The new chart in place of `previous`, opening where Health's anchor puts it after what that
            /// showed (ScopeChange), with Health's switch; drawing the card's points if they're at its grain.
            private func finishSwitch(
                from previous: EngineChartView,
                in container: UIView,
                _ shown: Coordinator,
                opening: Double?
            ) {
                guard let switching = shown.switching, switching.previous === previous else { return }
                shown.switching = nil
                let visible = shown.visible ?? previous.visible
                var drawn = shown.drawn ?? Drawn()
                if !drawn.fits { drawn = drawn.emptied }
                let chart = make(
                    drawn,
                    visible: visible,
                    extent: shown.extent,
                    opening: switching.opening ?? opening,
                    shown
                )
                shown.drawn = drawn
                install(chart, in: container, replacing: previous)
            }

            /// Where a chart showing `visible` at once opens after `previous`, as Health's does (ScopeChange).
            static func opening(after previous: EngineChartView, drawn: Drawn, visible: Double) -> Double? {
                let snap = snap(drawn, visible: visible)
                return previous.showing.map { showing in
                    ScopeChange.opening(
                        at: ScopeChange.anchor(after: showing, grain: snap, mostRecent: Date().timeIntervalSince1970),
                        grain: snap,
                        periods: ScopeChange.periods(in: visible, grain: snap)
                    )
                }
            }
        #endif

        private func positionBinding() -> Binding<ChartValue>? {
            axes.xPosition.flatMap { ChartValues.binding($0) }
        }

        #if canImport(UIKit) && !os(watchOS)
            /// Tells the card where the chart now shows from, after this update.
            private func tell(_ from: Double, _ shown: Coordinator) {
                guard let position = positionBinding() else { return }
                shown.told = from
                // Once, after this update, with where it shows by then: telling it an older place would have
                // the chart sent back there as the card's own setting.
                guard !shown.telling else { return }
                shown.telling = true
                DispatchQueue.main.async {
                    shown.telling = false
                    guard let told = shown.told else { return }
                    shown.write(told)
                    // A number where x reads numbers, else a date.
                    position.wrappedValue =
                        shown.numbers ? .number(told) : ChartValues.moment(Date(timeIntervalSince1970: told))
                }
            }
        #endif

        /// The layers for the engine, each in its color: the card's (`foregroundStyle(_:)`), else its
        /// series' (`chartForegroundStyleScale`, else Swift Charts' colors in turn), else the accent color.
        /// Colors made once and kept, so a layer looks the same as its points change and isn't drawn anew.
        /// Marks across the plot's width (`RectangleMark(y:)`, `BarMark(y:)`) reach over `extent`, x's whole
        /// stretch: their shares of it made values on x.
        private func layers(_ drawn: Drawn, _ shown: Coordinator, extent: (Double, Double)) -> [ChartSeries] {
            var drawn = ordered(drawn)
            let width = extent.1 - extent.0
            for index in drawn.layers.indices where drawn.layers[index].xInPlot {
                drawn.layers[index].x = drawn.layers[index].x.map { extent.0 + $0 * width }
                drawn.layers[index].ends = drawn.layers[index].ends?.map { extent.0 + $0 * width }
                drawn.layers[index].step = width
            }
            // On a warped x scale, marks stand where their values warp to; centered bars a slot of the least step
            // between them there, as Swift Charts' bars keep one width.
            if let warp = xWarp {
                let centers = Set(drawn.layers.filter(\.centered).flatMap(\.x).map(warp.apply)).sorted()
                let least = zip(centers.dropFirst(), centers).map { $0 - $1 }.min() ?? 1
                for index in drawn.layers.indices where !drawn.layers[index].xInPlot {
                    drawn.layers[index].x = drawn.layers[index].x.map(warp.apply)
                    drawn.layers[index].ends = drawn.layers[index].ends?.map(warp.apply)
                    if drawn.layers[index].centered { drawn.layers[index].step = least }
                }
            }
            var named: [String] = []
            for layer in drawn.layers where layer.styled && !named.contains(layer.name) { named.append(layer.name) }
            // Stacked bars are square where others stand on them, the topmost rounded.
            let under = Set(
                drawn.layers.indices.filter { index in
                    let layer = drawn.layers[index]
                    guard layer.values != nil else { return false }
                    let at = Set(layer.kind == .row ? layer.y : layer.x)
                    return drawn.layers[(index + 1)...].contains { above in
                        above.kind == layer.kind && above.values != nil
                            && !at.isDisjoint(with: above.kind == .row ? above.y : above.x)
                    }
                }
            )
            Self.paint(drawn.layers.compactMap(\.style))
            return drawn.layers.enumerated().flatMap { index, layer -> [ChartSeries] in
                var color =
                    layer.color ?? (layer.styled ? axes.color(of: layer.name, seen: named) : nil)
                    ?? Self.markColor(ink: axes.ink)
                if let opacity = layer.opacity { color = color.opacity(opacity) }
                let made = shown.colors[color] ?? ChartColor(color)
                shown.colors[color] = made
                let paint = layer.style.flatMap { Self.painted[$0] }
                // A rule at a period stands in its middle; a centered bar's slot has its value in the middle.
                // Marks one by one at a unit stand in its band's middle, a line's and an area's points too.
                let middle = layer.inUnitBands && [.line, .area, .point, .curve].contains(layer.kind)
                let rule = layer.kind == .marks && layer.unit != nil
                let shift = rule || middle ? layer.slot / 2 : layer.centered ? -layer.slot / 2 : 0
                // On a warped scale, drawn where the values warp to.
                let warp = axes.yWarp
                // Months and years the middle of their own span, as long as it is (a day's is near enough its slot's).
                var xs = layer.x.map { $0 + shift }
                if shift > 0, layer.inUnitBands, let unit = layer.unit, [.month, .quarter, .year].contains(unit) {
                    xs = layer.x.map { x in
                        Calendar.current.dateInterval(of: unit, for: Date(timeIntervalSince1970: x)).map {
                            $0.start.timeIntervalSince1970 + $0.duration / 2
                        } ?? x + shift
                    }
                }
                let top = SeriesColumns(x: xs, y: warp.map { warp in layer.y.map(warp.apply) } ?? layer.y)
                let name = layer.name.isEmpty ? layer.label : layer.name
                var look = PlotLayer.Look()
                // A rule along x a line, round at its ends; a rectangle square.
                look.shape =
                    layer.kind == .rect
                    ? (layer.rule ? .capsule : .flat) : layer.span ? .span : under.contains(index) ? .flat : .standing
                look.yInPlot = layer.yInPlot
                // Dashed, a rule along x is stroked, as its dashes need.
                look.strokedRule = layer.kind == .rect && layer.rule && !(layer.lineStyle?.dash.isEmpty ?? true)
                look.width = layer.barWidth ?? .automatic
                look.cornerRadius = layer.cornerRadius ?? 1.5
                look.curve = layer.curve ?? .linear
                // `symbolSize` is the point's area, as Swift Charts': 50 square points, 4 round.
                look.radius = layer.symbolSize.map { ($0 / .pi).squareRoot() } ?? 4
                look.symbol = layer.symbol ?? .circle
                look.border = layer.border
                look.group = layer.group
                look.offset = layer.offset
                look.edges = layer.edges
                look.clip = layer.clip
                look.join = layer.kind == .rect ? layer.join : nil
                look.blend = layer.blend
                if layer.inUnitBands, layer.kind == .bar { look.band = layer.unit }
                if layer.binned, layer.kind == .bar { look.bandEnds = layer.ends }
                // Names down y written in their rows' tops, the room for them kept there; none where y's hidden, a
                // row's bar in its middle, as Swift Charts draws it (iOS 27, measured).
                var mark = layer.mark
                if axes.yHidden, case .rows = mark { mark = .rows(label: 0) }
                let drawnLayer = ChartSeries(
                    mark: mark,
                    color: made,
                    name: name,
                    top: top,
                    base: layer.base.map { base in
                        SeriesColumns(x: layer.ends ?? top.x, y: warp.map { warp in base.map(warp.apply) } ?? base)
                    },
                    values: layer.values,
                    look: look,
                    stroke: layer.lineStyle.map(Self.stroke)
                        ?? layer.dash.map { index in
                            ChartSeries.Stroke(
                                width: 2,
                                cap: .round,
                                dash: Self.dashes[index % Self.dashes.count]?.map { NSNumber(value: Double($0)) }
                            )
                        },
                    shadow: layer.shadow,
                    blur: layer.blur,
                    source: layer.id,
                    maskOf: layer.maskOf,
                    fill: paint.map { paint in
                        .init(
                            image: paint.image,
                            opacity: layer.opacity ?? 1,
                            alignsWithPlot: layer.alignsWithPlot,
                            style: layer.style,
                            linear: paint.linear
                        )
                    }
                )
                // A line's points in its shape, hollow, over it, as Swift Charts draws them.
                guard layer.kind == .line, layer.symbol != nil else { return [drawnLayer] }
                look.hollow = true
                return [
                    drawnLayer,
                    ChartSeries(
                        mark: .points,
                        color: made,
                        name: name,
                        top: top,
                        look: look,
                        source: layer.id,
                        maskOf: layer.maskOf
                    ),
                ]
            }
        }

        /// How a style that isn't a color is drawn: a linear gradient as its colors along it, else as SwiftUI
        /// draws it in a square.
        struct Paint {
            var image: CGImage?
            var linear: ChartSeries.Fill.Linear?
        }

        /// Each style made once while the app runs: kept for every chart that uses it.
        @MainActor static var painted: [ChartValue: Paint] = [:]

        /// The styles not made yet: linear gradients left to be worked out where the chart's drawn, in its traits (their
        /// colors may be the card's own, light or dark, `PlotScene.style(of:)`), the rest drawn by SwiftUI all at once
        /// (each drawing takes several milliseconds however small, iOS 27, measured).
        static func paint(_ styles: [ChartValue]) {
            var drawing: [ChartValue] = []
            for style in styles where painted[style] == nil && !drawing.contains(style) {
                if Self.worksOut(style) { painted[style] = Paint() } else { drawing.append(style) }
            }
            guard !drawing.isEmpty else { return }
            let took = Lab.started()
            defer { Lab.note("paint", since: took) }
            let images = textures(drawing)
            for (style, image) in zip(drawing, images) {
                painted[style] = Paint(image: image, linear: image.flatMap { linear(style, texture: $0) })
            }
        }

        /// A linear gradient's ends, shares of the frame, where it has them.
        nonisolated static func ends(_ symbol: ChartSymbol) -> (start: UnitPoint, end: UnitPoint)? {
            switch (symbol.type, symbol.name) {
            case (_, "gradient"): (.top, .bottom)
            case ("LinearGradient", _), (_, "linearGradient"):
                (ChartValues.unitPoint(symbol.arguments["startPoint"]) ?? .top, ChartValues.unitPoint(symbol.arguments["endPoint"]) ?? .bottom)
            default: nil
            }
        }

        /// Whether `blended(_:in:)` works a style out: a linear gradient of colors the card wrote, `Color.gradient`.
        nonisolated static func worksOut(_ style: ChartValue) -> Bool {
            guard case .symbol(let symbol) = style, ends(symbol) != nil else { return false }
            if symbol.name == "gradient" { return ChartValues.color(symbol.arguments["self"]) != nil }
            guard symbol.arguments["colors"] != nil || symbol.arguments["stops"] != nil else { return false }
            return !(ChartValues.gradient(symbol.arguments)?.stops.isEmpty ?? true)
        }

        /// `LinearGradient(colors:…)` (`stops:`) with its colors blended as SwiftUI blends them (iOS 27, measured:
        /// in Oklab, the middle of red and blue within 2 of Swift Charts'), and `Color.gradient`, worked out
        /// rather than drawn, its colors as they are in `traits` (a level of the card's tint is light or dark).
        nonisolated static func blended(_ style: ChartValue, in traits: ChartTraits) -> ChartSeries.Fill.Linear? {
            guard case .symbol(let symbol) = style, let (start, end) = ends(symbol) else { return nil }
            if symbol.name == "gradient" {
                // `Color.gradient`: from a lighter color at the top to the color 0.7 of the way down, the color
                // from there, blended in sRGB (iOS 27, measured on eight colors: the top is 0.885 of each sRGB
                // component and 0.197 more, within 5.5 of 255; white alone darkens on to 0.9 at the bottom).
                guard let color = ChartValues.color(symbol.arguments["self"]) else { return nil }
                let (red, green, blue, alpha) = Self.components(color, in: traits)
                let light = { (value: CGFloat) in 0.885 * value + 0.197 }
                guard
                    let gradient = CGGradient(
                        colorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB)!,
                        colorComponents: [light(red), light(green), light(blue), alpha, red, green, blue, alpha],
                        locations: [0, 0.7],
                        count: 2
                    )
                else { return nil }
                return .init(
                    gradient: gradient,
                    start: CGPoint(x: start.x, y: start.y),
                    end: CGPoint(x: end.x, y: end.y)
                )
            }
            guard
                symbol.arguments["colors"] != nil || symbol.arguments["stops"] != nil,
                let stops = ChartValues.gradient(symbol.arguments)?.stops, !stops.isEmpty
            else { return nil }
            let known = stops.map { stop in
                let (red, green, blue, alpha) = Self.components(stop.color, in: traits)
                // sRGB's curve undone, extended past 0 and 1.
                let linear = { (value: CGFloat) -> Double in
                    let value = Double(value)
                    let size = abs(value)
                    return (size <= 0.04045 ? size / 12.92 : pow((size + 0.055) / 1.055, 2.4)) * (value < 0 ? -1 : 1)
                }
                return (
                    location: Double(stop.location), lab: Oklab(linear: (linear(red), linear(green), linear(blue))),
                    alpha: Double(alpha)
                )
            }
            let count = 64
            var components: [CGFloat] = []
            var locations: [CGFloat] = []
            for step in 0..<count {
                let at = Double(step) / Double(count - 1)
                let after = known.firstIndex { $0.location >= at } ?? known.count - 1
                let before = max(after - 1, 0)
                let (a, b) = (known[before], known[after])
                let share =
                    b.location > a.location
                    ? min(max((at - a.location) / (b.location - a.location), 0), 1) : (at >= b.location ? 1 : 0)
                let lab = a.lab.mixed(with: b.lab, share)
                let (red, green, blue) = lab.linear
                components += [red, green, blue, a.alpha + (b.alpha - a.alpha) * share].map { CGFloat($0) }
                locations.append(at)
            }
            guard
                let gradient = CGGradient(
                    colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
                    colorComponents: components,
                    locations: locations,
                    count: count
                )
            else { return nil }
            return .init(gradient: gradient, start: CGPoint(x: start.x, y: start.y), end: CGPoint(x: end.x, y: end.y))
        }

        /// A color in Oklab (Björn Ottosson's), from and to linear sRGB.
        struct Oklab {
            var l: Double
            var a: Double
            var b: Double

            init(linear: (Double, Double, Double)) {
                let (r, g, b) = linear
                let cube = { (x: Double) in x < 0 ? -pow(-x, 1.0 / 3) : pow(x, 1.0 / 3) }
                let l = cube(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
                let m = cube(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
                let s = cube(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
                self.l = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
                self.a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
                self.b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
            }

            init(l: Double, a: Double, b: Double) { (self.l, self.a, self.b) = (l, a, b) }

            func mixed(with other: Oklab, _ share: Double) -> Oklab {
                Oklab(l: l + (other.l - l) * share, a: a + (other.a - a) * share, b: b + (other.b - b) * share)
            }

            var linear: (Double, Double, Double) {
                let l = pow(self.l + 0.3963377774 * a + 0.2158037573 * b, 3)
                let m = pow(self.l - 0.1055613458 * a - 0.0638541728 * b, 3)
                let s = pow(self.l - 0.0894841775 * a - 1.2914855480 * b, 3)
                return (
                    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
                )
            }
        }

        /// A style that isn't a color, a gradient, as SwiftUI draws it filling a square: laid over each mark's
        /// frame it is the style there, a linear gradient's points being shares of the frame, and its colors
        /// blend as SwiftUI blends them (iOS 27, measured: perceptually, not in sRGB).
        static func textures(_ styles: [ChartValue]) -> [CGImage?] {
            let fills = styles.map { ChartValues.shapeStyle($0) ?? AnyShapeStyle(.clear) }
            let side = textureSide
            let renderer = ImageRenderer(
                content: VStack(spacing: 0) {
                    ForEach(fills.indices, id: \.self) { index in Rectangle().fill(fills[index]).frame(width: side, height: side) }
                }
            )
            renderer.scale = 1
            guard let sheet = renderer.cgImage else { return styles.map { _ in nil } }
            return styles.indices.map { index in sheet.cropping(to: CGRect(x: 0, y: Double(index) * side, width: side, height: side)) }
        }

        static let textureSide = 64.0

        /// A linear gradient's ends (`.gradient` runs top to bottom) and its colors as SwiftUI drew them
        /// along it, taken from `texture`.
        static func linear(_ style: ChartValue, texture: CGImage) -> ChartSeries.Fill.Linear? {
            guard case .symbol(let symbol) = style, let (start, end) = ends(symbol) else { return nil }
            let side = texture.width
            guard side > 1, start != end,
                let context = CGContext(
                    data: nil, width: side, height: texture.height, bitsPerComponent: 8, bytesPerRow: side * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else { return nil }
            context.draw(texture, in: CGRect(x: 0, y: 0, width: side, height: texture.height))
            guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            // Pixel centers along the line from end to end, rows counted from the top.
            let count = 64
            var components: [CGFloat] = []
            var locations: [CGFloat] = []
            for step in 0..<count {
                let share = Double(step) / Double(count - 1)
                let x = (start.x + (end.x - start.x) * share) * Double(side - 1)
                let y = (start.y + (end.y - start.y) * share) * Double(texture.height - 1)
                let pixel = (Int(y.rounded()) * side + Int(x.rounded())) * 4
                let alpha = CGFloat(data[pixel + 3]) / 255
                let unpremultiplied = { (value: UInt8) in alpha > 0 ? CGFloat(value) / 255 / alpha : 0 }
                components += [unpremultiplied(data[pixel]), unpremultiplied(data[pixel + 1]), unpremultiplied(data[pixel + 2]), alpha]
                locations.append(share)
            }
            guard
                let gradient = CGGradient(
                    colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colorComponents: components, locations: locations, count: count
                )
            else { return nil }
            return .init(gradient: gradient, start: CGPoint(x: start.x, y: start.y), end: CGPoint(x: end.x, y: end.y))
        }

        /// The layers in the order they're drawn: by `zIndex`, the higher over the lower, else as written.
        private func ordered(_ drawn: Drawn) -> Drawn {
            var drawn = drawn
            drawn.layers = drawn.layers.enumerated().sorted { ($0.element.zIndex, $0.offset) < ($1.element.zIndex, $1.offset) }.map(\.element)
            return drawn
        }

        /// A `lineStyle` as the engine strokes it.
        static func stroke(_ style: StrokeStyle) -> ChartSeries.Stroke {
            .init(
                width: style.lineWidth,
                cap: style.lineCap,
                dash: style.dash.isEmpty ? nil : style.dash.map { NSNumber(value: $0) }
            )
        }

        /// A color's sRGB components, extended past 0 and 1.
        /// A color's extended sRGB components as it is in `traits`: a color of the card's own (a level of its tint,
        /// light or dark) resolved there first; read as it came, one resolving for its traits read black.
        nonisolated static func components(_ color: Color, in traits: ChartTraits) -> (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
            let resolved = traits.resolve(ChartColor(color))
            guard let space = CGColorSpace(name: CGColorSpace.extendedSRGB),
                let srgb = resolved.converted(to: space, intent: .defaultIntent, options: nil),
                let parts = srgb.components, parts.count >= 4
            else { return (0, 0, 0, 1) }
            return (parts[0], parts[1], parts[2], parts[3])
        }

        /// The series `foregroundStyle(by:)` names, in the order the marks first name them, each in its
        /// color: what Swift Charts' legend lists.
        static func legend(_ marks: [ChartNode], axes: ChartAxes) -> [(name: String, color: Color)] {
            // Styled by numbers: the scale's own legend (EngineShadeLegend), not an entry a value.
            if EngineShades(marks, axes: axes) != nil { return [] }
            let names = ChartMarkFacts.survey(marks).series
            return ChartAxes.ordered(names, by: axes.styleOrder).map { name in
                (name, axes.color(of: name, seen: names))
            }
        }

        /// The legend's lines and discs: `lineStyle(by:)`'s values in their style, on the series of the same
        /// name where there is one, else entries of their own; `symbolSize(by:)`'s names, or for numbers the
        /// values an axis would mark, each as a disc as big as its points.
        static func legendStyles(_ marks: [ChartNode], axes: ChartAxes, into legend: inout EngineLegend) {
            let survey = ChartMarkFacts.survey(marks)
            let (dashed, shaped, sizeNames) = (survey.dashed, survey.shaped, survey.sizeNames)
            let (sizeMost, sizeLeast) = (survey.sizeMost, survey.sizeLeast)
            let plain = seriesColors[0]
            for value in ChartAxes.ordered(dashed, by: axes.lineStyleOrder) {
                let place = axes.lineStylePlace(of: value, seen: dashed)
                legend.dashes[value] =
                    axes.lineStyle(of: value, seen: dashed)
                    ?? StrokeStyle(lineWidth: 2, lineCap: .round, dash: dashes[place % dashes.count] ?? [])
                if !legend.entries.contains(where: { $0.name == value }) { legend.entries.append((value, plain)) }
            }
            // Shapes by a value no series names: an entry each, in its shape (iOS 27, measured).
            let shapes = ChartAxes.ordered(shaped, by: axes.symbolOrder)
            for value in shapes where !legend.entries.contains(where: { $0.name == value }) {
                legend.symbols[value] = axes.symbol(of: value, seen: shaped)
                legend.entries.append((value, plain))
            }
            func disc(_ area: Double) -> Double { 2 * (max(area, 0) / .pi).squareRoot() }
            for name in ChartAxes.ordered(sizeNames, by: axes.sizeOrder) {
                legend.discs[name] = disc(axes.size(of: name) ?? largestSymbol * sizeShare(name, sizeNames, axes))
                if !legend.entries.contains(where: { $0.name == name }) { legend.entries.append((name, plain)) }
            }
            if sizeMost > 0 {
                // As an axis marks them: steps of a round number, out to the first past the most.
                let step = AxisTicks.automatic(0, sizeMost)
                var value = step
                while value < sizeMost + step - step * 1e-9 {
                    let name = value.formatted()
                    legend.discs[name] = disc(size(value, least: sizeLeast, most: sizeMost, axes: axes))
                    legend.entries.append((name, plain))
                    value += step
                }
            }
        }

        /// The shapes the legend shows its series in where their marks have one (`symbol(_:)`,
        /// `symbol(by:)`), filled, as Swift Charts' legend does.
        static func legendSymbols(_ marks: [ChartNode], axes: ChartAxes) -> [String: PointSymbol] {
            // Each series' first mark with a shape, as the scale gives it.
            let firsts = ChartMarkFacts.survey(marks).symbols
            var found: [String: PointSymbol] = [:]
            for first in firsts {
                found[first.name] = first.value.map { axes.symbol(of: $0, seen: first.seen) } ?? first.named
            }
            return found
        }

        /// A named size's share of the largest (`symbolSize(by:)`): by its place among the names, the scale's
        /// order first, the first none and the last all.
        static func sizeShare(_ name: String, _ seen: [String], _ axes: ChartAxes) -> Double {
            let count = axes.sizeOrder.count + seen.filter { !axes.sizeOrder.contains($0) }.count
            let place = Double(ChartAxes.place(name, in: seen, order: axes.sizeOrder))
            return count > 1 ? place / Double(count - 1) : 1
        }

        /// The color of the series at `index` among those `foregroundStyle(by:)` names: the card's colors in
        /// turn (`chartForegroundStyleScale(range:)`), else Swift Charts'.
        static func seriesColor(_ index: Int, axes: ChartAxes) -> Color {
            let colors = axes.styleRange.isEmpty ? seriesColors : axes.styleRange
            return colors[index % colors.count]
        }

        /// Swift Charts' colors for series named by `foregroundStyle(by:)`, in turn.
        static let seriesColors: [Color] = [.blue, .green, .orange, .purple, .red, .cyan, .yellow]

        /// How much of y shows at once, scrolling along it.
        private func yWindow(_ drawn: Drawn) -> Double? {
            guard axes.scroll?.contains(.vertical) == true else { return nil }
            return axes.yVisible.map { Self.namesShown($0, of: drawn.rows.count) }
        }

        /// How many of `count` names show at once for `chartXVisibleDomain(length:)` (`chartYVisibleDomain`) of `length`:
        /// Swift Charts reads it as a share of the `count - 1` steps from the first name to the last, and shows that
        /// share of all `count` (iOS 27, measured: 3 of 12 show 3.27, 6 of 12 6.55, 3 of 5 3.75, 4 of 5 all five; 4, 8
        /// and 12 of 30 rows 4.14, 8.28, 12.43). Along numbers or dates, `length` itself.
        static func namesShown(_ length: Double, of count: Int) -> Double {
            count > 1 ? length * Double(count) / Double(count - 1) : length
        }

        /// Where scrolling along y opens (`chartScrollPosition(initialY:)`, `chartScrollPosition(y:)`), as the top of
        /// what shows: a name at the top, a number at the bottom (iOS 27, measured: "Item 5" shows from Item 5 down,
        /// 25 from 25 up).
        private func yOpening(_ drawn: Drawn) -> Double? {
            guard let window = yWindow(drawn) else { return nil }
            let asked = axes.yPosition.flatMap { ChartValues.binding($0)?.wrappedValue } ?? axes.yStart
            if let name = ChartValues.string(asked), !drawn.rows.isEmpty {
                return drawn.rows.firstIndex(of: name).map { Double(drawn.rows.count - $0) }
            }
            return ChartValues.number(asked).map { Double($0) + window }
        }

        /// What the chart's made with for the marks drawn: its layers over `extent`, how much shows at once and where it
        /// opens, its axes and scales.
        private func setup(
            _ drawn: Drawn,
            visible: Double,
            extent: (Double, Double),
            opening: Double?,
            _ shown: Coordinator,
            withLayers: Bool = true
        ) -> PlotScene.Setup {
            var setup = PlotScene.Setup(visible: visible)
            setup.opening = opening
            // As the card sets it, else over everything with 0, as Swift Charts' (rows one each).
            setup.yDomain = drawn.rows.isEmpty ? axes.yDomain : 0...Double(drawn.rows.count)
            // Scrolling along y, as much as `chartYVisibleDomain(length:)` says shows at once.
            // Rows show a little more than asked (iOS 27, measured: 4, 8 and 12 rows show 4.14, 8.28 and 12.43 in 202 and
            // 282 points); numbers just what's asked.
            setup.yWindow = yWindow(drawn)
            setup.yOpening = yOpening(drawn)
            setup.yWarp = drawn.rows.isEmpty ? axes.yWarp : nil
            setup.xWarp = xWarp
            setup.xPadding = axes.xPadding ?? (0, 0)
            setup.yPadding = axes.yPadding ?? (0, 0)
            // The card's axes, else Swift Charts' own. x reads dates unless its marks plot numbers there.
            let dates = ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"]).map { $0 == .dates } ?? true
            if drawn.levelsOnly || drawn.xInPlot {
                // Nothing along x, no x axis, as Swift Charts draws none.
                setup.xAxes = []
            } else if let x = EngineAxis.written(
                ink: axes.ink,
                axes.x,
                dates: dates && drawn.categories.isEmpty,
                x: true,
                visible: visible,
                fonts: fonts,
                names: drawn.categories
            ) {
                setup.xAxes = x
            } else if !drawn.categories.isEmpty {
                let axis = EngineAxis(
                    values: .listed((0...drawn.categories.count).map(Double.init)),
                    dates: false,
                    x: true,
                    visible: visible
                )
                axis.names = drawn.categories
                setup.xAxes = [axis]
            } else if !dates {
                setup.xAxes = [
                    EngineAxis(values: .automatic(desiredCount: nil), dates: false, x: true, visible: visible)
                ]
            }
            if !drawn.rows.isEmpty {
                // Names down y: a line at each row's edge, the name inside at its top.
                let axis = EngineAxis(
                    values: .listed((0...drawn.rows.count).map(Double.init)),
                    dates: false,
                    x: false,
                    visible: visible
                )
                axis.names = [""] + drawn.rows.reversed()
                axis.inside = true
                setup.yAxes = [axis]
            } else if let y = EngineAxis.written(
                ink: axes.ink,
                axes.y,
                dates: false,
                x: false,
                visible: visible,
                fonts: fonts
            ) {
                setup.yAxes = y
            } else if drawn.yInPlot {
                // Nothing along y, no y axis, as Swift Charts draws none: the marks span the plot's height.
                setup.yAxes = []
                setup.yDomain = 0...1
            }
            // `chartXAxis(.hidden)`: neither its lines nor its values, the plot all the chart's.
            // Months with their year only over marks months or longer.
            let months = drawn.layers.contains { [.month, .quarter, .year].contains($0.unit) }
            for axis in setup.xAxes { axis.yearsOnMonths = months }
            if axes.xHidden { setup.xAxes = [] }
            if axes.yHidden { setup.yAxes = [] }
            // As Swift Charts', y takes in 0 and everything, scrolling or not, and a swipe rests where it coasts to
            // unless the card aligns it.
            setup.includesZero = axes.yIncludesZero
            setup.scrollTarget = axes.scrollTarget
            (setup.centersBars, setup.fitsEnds, setup.keepsLastLabel) = laid(drawn)
            setup.unclipped = axes.scroll?.contains(.horizontal) != true
            if withLayers { setup.layers = layers(drawn, shown, extent: extent) }
            setup.extent = extent
            return setup
        }

        #if canImport(UIKit) && !os(watchOS)
            private func make(
                _ drawn: Drawn,
                visible: Double,
                extent: (Double, Double),
                opening: Double?,
                _ shown: Coordinator
            ) -> EngineChartView {
                let setup = setup(drawn, visible: visible, extent: extent, opening: opening, shown)
                let chart = EngineChartView(layers: [], visible: visible, opening: opening)
                chart.configure(setup)
                shown.written = (axes.x, axes.y)
                if let place {
                    chart.onGeometry = { [weak place] geometry in
                        if place?.geometry != geometry { place?.geometry = geometry }
                        let plot = CGRect(origin: CGPoint(x: geometry.left, y: geometry.top), size: geometry.plot)
                        if place?.plot != plot { place?.plot = plot }
                    }
                }
                // `chartXSelection(value: $picked)`: the x under a held finger, a date unless the property
                // holds numbers.
                // A name where x holds names: the one whose band it's in.
                if let selection = axes.xSelection.flatMap({ ChartValues.binding($0) }) {
                    let kind = ChartValues.bindingKind(axes.xSelection)
                    let names = drawn.categories
                    chart.onSelect = { x in
                        selection.wrappedValue =
                            x.map { x -> ChartValue in
                                if kind == "string" || !names.isEmpty {
                                    return names.isEmpty
                                        ? .null : .string(names[min(max(Int(x.rounded(.down)), 0), names.count - 1)])
                                }
                                return kind == "number" ? .number(x) : ChartValues.moment(Date(timeIntervalSince1970: x))
                            } ?? .null
                    }
                }
                // `chartXSelection(range:)`: `{lowerBound, upperBound}`, numbers or dates as x holds them.
                if let selection = rangeSelection.flatMap({ ChartValues.binding($0) }) {
                    let dates = ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"]).map { $0 == .dates } ?? true
                    let read = { (x: Double) -> ChartValue in
                        dates ? ChartValues.moment(Date(timeIntervalSince1970: x)) : .number(x)
                    }
                    chart.onSelectRange = { span in
                        selection.wrappedValue =
                            span.map { .object(["lowerBound": read($0.0), "upperBound": read($0.1)]) } ?? .null
                    }
                }
                // `chartYSelection(range:)`: `{lowerBound, upperBound}` up y, numbers or dates as y holds them.
                if let selection = yRangeSelection.flatMap({ ChartValues.binding($0) }) {
                    let dates = ChartAxis.Kind(marks: marks, arguments: ["y", "yStart"]).map { $0 == .dates } ?? false
                    let read = { (y: Double) -> ChartValue in
                        dates ? ChartValues.moment(Date(timeIntervalSince1970: y)) : .number(y)
                    }
                    chart.onSelectYRange = { span in
                        let bounds = span.map {
                            ChartValue.object(["lowerBound": read($0.0), "upperBound": read($0.1)])
                        }
                        selection.wrappedValue = bounds ?? .null
                    }
                }
                // `chartYSelection(value:)`: the number up y under the finger; a name where y holds names.
                if let selection = axes.ySelection.flatMap({ ChartValues.binding($0) }) {
                    let rows = drawn.rows
                    chart.onSelectY = { y in
                        selection.wrappedValue =
                            y.map { y -> ChartValue in
                                guard !rows.isEmpty else { return .number(y) }
                                let row = rows.count - 1 - Int(y.rounded(.down))
                                return rows.indices.contains(row) ? .string(rows[row]) : .null
                            } ?? .null
                    }
                }
                // `chartScrollPosition(y:)`: scrolled along y, the name at the top, else the number at the bottom, as
                // `yOpening` reads it.
                if let position = axes.yPosition.flatMap({ ChartValues.binding($0) }),
                    let window = yWindow(drawn)
                {
                    let rows = drawn.rows
                    chart.onScrollY = { top in
                        let now: ChartValue
                        if rows.isEmpty {
                            now = .number(top - window)
                        } else {
                            let row = rows.count - Int((top - 1e-6).rounded(.up))
                            guard rows.indices.contains(row) else { return }
                            now = .string(rows[row])
                        }
                        if position.wrappedValue != now { position.wrappedValue = now }
                    }
                }
                chart.replace(setup.layers, from: extent.0, to: extent.1)
                let dates = xDates
                chart.speak = { Self.spoken(drawn, dates: dates) }
                chart.onShown = { [weak shown, weak chart] now in
                    guard let shown, let chart, shown.chart === chart else { return }
                    guard shown.told.map({ abs($0 - now.from) > shown.near }) ?? true else { return }
                    // Moving, only as it goes on by a quarter of what shows, enough for the card to load ahead
                    // of it; where it comes to rest always.
                    if chart.moving, let told = shown.told, abs(told - now.from) < chart.visible / 4 { return }
                    // At most every tenth of a second as it scrolls, the last place always: each telling
                    // evaluates the card again, and the place it shows from needn't follow every frame.
                    shown.showing = now.from
                    let wait = shown.toldAt + 0.1 - CACurrentMediaTime()
                    guard wait > 0 else {
                        shown.toldAt = CACurrentMediaTime()
                        tell(now.from, shown)
                        return
                    }
                    guard !shown.waiting else { return }
                    shown.waiting = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak shown] in
                        shown?.waiting = false
                        guard let shown, shown.chart === chart, let from = shown.showing else { return }
                        shown.toldAt = CACurrentMediaTime()
                        if shown.told.map({ abs($0 - from) > shown.near }) ?? true { tell(from, shown) }
                    }
                }
                shown.chart = chart
                shown.told = opening
                if let opening { shown.write(opening) }
                return chart
            }
        #endif

        /// How x reaches for the marks drawn, as Swift Charts lays it out: a plot's bars at a unit (`BarPlot`) scrolling
        /// centered on their dates; not scrolling, from the first bar's edge to the last's (bars at numbers on a numbers
        /// axis rounded out from 0 instead, the end ones half past it); marks one by one at a unit in their bands, the
        /// last value's label running on past the chart's edge.
        private func laid(_ drawn: Drawn) -> (centersBars: Bool, fitsEnds: Bool, keepsLastLabel: Bool) {
            let scrolls = axes.scroll?.contains(.horizontal) == true
            let fitsEnds =
                !scrolls && axes.xDates == nil && drawn.categories.isEmpty && !drawn.layers.contains(where: \.centered)
                && !drawn.marksAtUnits
            return (
                scrolls && drawn.categories.isEmpty && !drawn.marksAtUnits, fitsEnds,
                drawn.layers.contains(where: \.inUnitBands)
            )
        }

        #if canImport(UIKit) && !os(watchOS)
            private func lay(_ chart: EngineChartView, _ drawn: Drawn) {
                (chart.centersBars, chart.fitsEnds, chart.keepsLastLabel) = laid(drawn)
            }

            /// Puts the chart in; over an old one, as Health changes its chart's span
            /// (HKInteractiveChartViewController `_replacePrimaryGraphViewControllerWithTimeScope:…`): the new
            /// comes in from 0.9 of its width (1.1 going to a longer span) as the old fades out stretched the
            /// other way, together in a quarter second.
            private func install(_ chart: EngineChartView, in container: UIView, replacing old: EngineChartView? = nil)
            {
                chart.frame = container.bounds
                chart.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                container.addSubview(chart)
                guard let old else { return }
                old.onShown = nil
                let closer = chart.visible < old.visible
                chart.alpha = 0
                chart.transform = CGAffineTransform(scaleX: closer ? 0.9 : 1.1, y: 1)
                UIView.animate(withDuration: 0.25) {
                    chart.alpha = 1
                    chart.transform = .identity
                    old.alpha = 0
                    old.transform = CGAffineTransform(scaleX: closer ? 1.1 : 0.9, y: 1)
                } completion: { _ in
                    old.removeFromSuperview()
                }
            }
        #endif

    }

    #if canImport(UIKit) && !os(watchOS)
        /// The chart's view in SwiftUI's layout, taking the room it's given, changed as the card changes it.
        struct EngineChartHost: UIViewRepresentable {
            var chart: EngineChart

            func makeCoordinator() -> EngineChart.Coordinator { EngineChart.Coordinator() }

            func makeUIView(context: Context) -> UIView { UIView() }

            func updateUIView(_ container: UIView, context: Context) {
                let animated = context.transaction.animation != nil && !context.transaction.disablesAnimations
                chart.update(container, context.coordinator, animated: animated)
            }
        }
    #endif

    /// The chart drawn as SwiftUI's paths and words, taking the room it's given as its view would, with what the card drew behind it
    /// and over it (its plot's style and its axes', its marks' annotations) where it says its marks stand. All in the
    /// one pass WidgetKit draws in, nothing measured after it's laid out coming back (iOS 27), and nothing written
    /// where it's drawn: WidgetKit draws a widget again from the start for any state written as it's drawn, over and
    /// over (iOS 27: a Live Activity's chart drawn five thousand times, its memory 2.5 GB at its peak).
    struct EngineChartStill: View {
        var chart: EngineChart
        @Environment(\.displayScale) private var scale
        @Environment(\.colorScheme) private var scheme
        @Environment(\.dynamicTypeSize) private var typeSize
        @Environment(\.chartHostsUIKitViews) private var hostsUIKitViews

        var body: some View {
            GeometryReader { geometry in
                let traits = StillTraits(scale: scale, scheme: scheme, typeSize: typeSize)
                let place = EnginePlace()
                if let drawing = chart.drawing(size: geometry.size, traits: traits, place: place) {
                    let _ = told(place, frame: geometry.frame(in: .named(EngineLayers.space)))
                    ZStack(alignment: .topLeading) {
                        if let style = chart.axes.plotStyle { EnginePlotStyle(node: style, place: place) }
                        ForEach(chart.axes.axisStyles.indices, id: \.self) { index in
                            EnginePlotStyle(node: EnginePlotStyle.backdrop(chart.axes.axisStyles[index]), place: place)
                        }
                        EngineDrawingView(drawing: drawing)
                            .modifier(EngineKnockouts(annotations: EngineAnnotation.of(chart.marks), place: place))
                        EngineAnnotations(
                            annotations: EngineAnnotation.of(chart.marks),
                            place: place,
                            ink: EngineChart.markColor(ink: chart.axes.ink)
                        )
                    }
                }
            }
        }

        private func told(_ drawn: EnginePlace, frame: CGRect) {
            guard hostsUIKitViews, let place = chart.place else { return }
            if place.geometry != drawn.geometry { place.geometry = drawn.geometry }
            if place.plot != drawn.plot { place.plot = drawn.plot }
            if place.chart != frame { place.chart = frame }
        }
    }

    extension EngineLegend {
        /// What a chart's legend lists, as Swift Charts' does.
        init(_ marks: [ChartNode], axes: ChartAxes, down: Bool = false) {
            self.init(
                entries: EngineChart.legend(marks, axes: axes),
                symbols: EngineChart.legendSymbols(marks, axes: axes),
                down: down
            )
            EngineChart.legendStyles(marks, axes: axes, into: &self)
        }
    }

    extension ChartAxes {
        /// A series' color: the scale's for it (pairs, mapping), else its place's among the colors in turn.
        @MainActor func color(of name: String, seen: [String]) -> Color {
            styles[name] ?? styleMapping?(name)
                ?? EngineChart.seriesColor(Self.place(name, in: seen, order: styleOrder), axes: self)
        }
    }
#endif
