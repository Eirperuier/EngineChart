#if canImport(SwiftUI)
    package import ChartEngine
    package import SwiftUI

    /// The view modifiers that configure a Chart: scales and axes, as the engine takes them, handed down to the
    /// chart (`ChartAxes`).
    extension ChartTables {
        /// A scale's domain as the names its values read as, the way marks name them.
        package static func scaleNames(_ value: ChartValue?) -> [String] {
            guard case .array(let items)? = value else { return [] }
            return items.compactMap { item in
                switch Plots.datum(item) {
                case .text(let name): name
                case .number(let number): number.formatted()
                default: nil
                }
            }
        }

        /// The area of the largest point named values are given with no scale, as Swift Charts gives it (iOS 27,
        /// measured), the others a share of it by their order.
        package static let largestSymbol: CGFloat = 1181

        /// A scale's values and what each is drawn with, as written: `domain:` and `range:`, or pairs held in a value
        /// (`(colorsByName)`), by their keys in order. What's drawn is empty for the values alone.
        package static func scalePairs(_ modifier: ChartModifier) -> (names: [String], drawn: [ChartValue]) {
            if case .object(let pairs)? = modifier.arguments["pairs"] {
                let keys = pairs.keys.sorted()
                return (keys, keys.compactMap { pairs[$0] })
            }
            let drawn: [ChartValue] = if case .array(let items)? = modifier.arguments["range"] { items } else { [] }
            return (scaleNames(modifier.arguments["domain"]), drawn)
        }

        /// A scale's mapping (`chartSymbolScale { name in … }`): its closure, run for a value where the chart asks.
        package static func run(_ modifier: ChartModifier) -> @Sendable (String) -> ChartValue {
            let mapping = modifier.functions["mapping"]
            return { name in mapping?.call([.string(name)]) ?? .null }
        }

        /// What a chart modifier does to the chart, as the engine takes it: its axes, scales, legend and what's drawn
        /// over and behind it, changed. Done from the outermost modifier in, as SwiftUI hands the environment down: the
        /// one written nearest the chart says last.
        package typealias Fold = @Sendable (inout ChartAxes, ChartModifier) -> Void

        /// Each chart modifier as the engine takes it, with no view: the same as `chartViewModifiers`.
        package static let chartAxesFolds: [String: Fold] = chartInteractionFolds.merging(chartAxisFolds) { first, _ in first }

        /// The chart's axes under `modifiers` (as written on it, nearest first) from `outer`'s, as the environment hands
        /// them down to it.
        package static func axes(_ modifiers: [ChartModifier], from outer: ChartAxes = ChartAxes()) -> ChartAxes {
            var axes = outer
            for modifier in modifiers.reversed() { chartAxesFolds[modifier.name]?(&axes, modifier) }
            return axes
        }

        /// Each chart modifier as the engine takes it: its fold, done to the chart's axes handed down; a range selected
        /// handed down as itself too.
        public static let chartViewModifiers: [String: Modifier] = chartAxesFolds.mapValues { fold in
            { view, modifier in
                var view = AnyView(view.transformEnvironment(\.chartAxes) { fold(&$0, modifier) })
                if let range = modifier.arguments["range"] {
                    if modifier.name == "chartXSelection" { view = AnyView(view.environment(\.chartRangeSelection, range)) }
                    if modifier.name == "chartYSelection" { view = AnyView(view.environment(\.chartYRangeSelection, range)) }
                }
                return view
            }
        }

        /// `chartXAxisLabel("Day", position: .bottom)`'s title.
        private static func title(_ modifier: ChartModifier) -> ChartAxes.Title {
            ChartAxes.Title(
                text: ChartValues.string(modifier.arguments["label"]) ?? "", position: ChartValues.positionName(modifier.arguments["position"]),
                alignment: ChartValues.alignment(modifier.arguments["alignment"]),
                spacing: ChartValues.number(modifier.arguments["spacing"]).map(Double.init),
                content: modifier.views["content"]
            )
        }

        /// Whether a scale type is one Swift Charts takes (`ChartValues.scaleType`): written with a domain or alone, it
        /// says the scale's warp.
        private static func typed(_ value: ChartValue?) -> Bool {
            guard let symbol = ChartValues.symbol(value), symbol.type == "ScaleType" else { return false }
            switch symbol.name {
            case "linear", "log", "squareRoot", "date", "category", "symmetricLog": return true
            case "power": return ChartValues.number(symbol.arguments["exponent"]) != nil
            default: return false
            }
        }

        private static func xScale(_ axes: inout ChartAxes, _ modifier: ChartModifier) {
            let type = modifier.arguments["type"]
            switch ChartDomain(modifier.arguments["domain"]) {
            // Numbers go to the chart, which widens them to its marks.
            case .numbers(let range):
                axes.xDomain = range
                axes.xType = typed(type) ? type : nil
                axes.xLog = ChartValues.isLog(type)
                axes.xWarp = ChartValues.scaleWarp(type)
            case .dates(let range): axes.xDates = range
            case .categories: break
            // The chart draws a log axis of its own.
            case .automatic(let includesZero):
                axes.xIncludesZero = includesZero
                axes.xLog = ChartValues.isLog(type)
                axes.xWarp = ChartValues.scaleWarp(type)
            case nil:
                guard typed(type) else { return }
                axes.xLog = ChartValues.isLog(type)
                axes.xWarp = ChartValues.scaleWarp(type)
            }
        }

        private static func yScale(_ axes: inout ChartAxes, _ modifier: ChartModifier) {
            let type = modifier.arguments["type"]
            switch ChartDomain(modifier.arguments["domain"]) {
            // Numbers go to the chart, which widens them to its marks.
            case .numbers(let range):
                axes.yDomain = range
                axes.yType = typed(type) ? type : nil
                axes.yLog = ChartValues.isLog(type)
                axes.yWarp = ChartValues.scaleWarp(type)
            case .dates, .categories: break
            // The chart draws a log axis of its own.
            case .automatic(let includesZero):
                axes.yIncludesZero = includesZero
                axes.yLog = ChartValues.isLog(type)
                axes.yWarp = ChartValues.scaleWarp(type)
            case nil:
                guard typed(type) else { return }
                axes.yLog = ChartValues.isLog(type)
                axes.yWarp = ChartValues.scaleWarp(type)
            }
        }

        /// `range: .plotDimension(startPadding:endPadding:)`: room left at the plot's ends.
        private static func padded(_ axes: inout ChartAxes, _ modifier: ChartModifier, x: Bool) {
            guard let (start, end) = ChartValues.plotPadding(modifier.arguments["range"]) else { return }
            if x { axes.xPadding = (start, end) } else { axes.yPadding = (start, end) }
        }

        private static let chartAxisFolds: [String: Fold] = [
            "chartXScale": { axes, modifier in
                xScale(&axes, modifier)
                padded(&axes, modifier, x: true)
            },
            "chartYScale": { axes, modifier in
                yScale(&axes, modifier)
                padded(&axes, modifier, x: false)
            },
            "chartXAxis": { axes, modifier in
                guard let nodes = modifier.content["content"] else {
                    axes.xHidden = ChartValues.visibility(modifier.arguments["visibility"]) == .hidden
                    return
                }
                axes.x = nodes
            },
            "chartYAxis": { axes, modifier in
                guard let nodes = modifier.content["content"] else {
                    axes.yHidden = ChartValues.visibility(modifier.arguments["visibility"]) == .hidden
                    return
                }
                axes.y = nodes
            },
            "chartOverlay": { axes, modifier in axes.overlays.insert(ChartLayer(modifier, place: .over), at: 0) },
            "chartBackground": { axes, modifier in axes.overlays.insert(ChartLayer(modifier, place: .behind), at: 0) },
            "chartXSelection": { axes, modifier in
                // A range goes to the chart, which knows whether its x axis holds dates.
                if let range = modifier.arguments["range"] {
                    axes.xRangeSelection = range
                    return
                }
                axes.xSelection = modifier.arguments["value"]
            },
            "chartYSelection": { axes, modifier in
                // A range up y, as `range:` along x.
                if let range = modifier.arguments["range"] {
                    axes.yRangeSelection = range
                    return
                }
                axes.ySelection = modifier.arguments["value"]
            },
            "chartAngleSelection": { axes, modifier in axes.angleSelection = modifier.arguments["value"] },
            "chartScrollableAxes": { axes, modifier in axes.scroll = ChartValues.axes(modifier.arguments["axes"]) ?? [] },
            "chartXVisibleDomain": { axes, modifier in
                axes.xVisible = ChartValues.number(modifier.arguments["length"]).map(Double.init)
            },
            "chartYVisibleDomain": { axes, modifier in
                axes.yVisible = ChartValues.number(modifier.arguments["length"]).map(Double.init)
            },
            "chartScrollPosition": { axes, modifier in
                if let x = modifier.arguments["initialX"] { axes.xStart = x }
                if let y = modifier.arguments["initialY"] { axes.yStart = y }
                if let x = modifier.arguments["x"] { axes.xPosition = x }
                if let y = modifier.arguments["y"] { axes.yPosition = y }
            },
            "chartScrollTargetBehavior": { axes, modifier in
                axes.scrollTarget = ChartScrollTarget(modifier.arguments["behavior"])
            },
            "chartLegend": { axes, modifier in
                // Views in place of the entries.
                if let views = modifier.views["content"] {
                    axes.legendContent = views
                    if modifier.arguments["position"] != nil {
                        axes.legendPosition = ChartValues.positionName(modifier.arguments["position"])
                    }
                    axes.legendAlignment = ChartValues.alignment(modifier.arguments["alignment"])
                    if let spacing = ChartValues.number(modifier.arguments["spacing"]) { axes.legendSpacing = Double(spacing) }
                    return
                }
                if modifier.arguments["visibility"] != nil {
                    axes.legend = ChartValues.visibility(modifier.arguments["visibility"])
                }
                if modifier.arguments["position"] != nil {
                    axes.legendPosition = ChartValues.positionName(modifier.arguments["position"])
                }
                if let alignment = ChartValues.alignment(modifier.arguments["alignment"]) { axes.legendAlignment = alignment }
                if let spacing = ChartValues.number(modifier.arguments["spacing"]) { axes.legendSpacing = Double(spacing) }
            },
            "chartForegroundStyleScale": { axes, modifier in
                let (names, written) = scalePairs(modifier)
                let colors = written.compactMap(ChartValues.color)
                if modifier.layoutContent["mapping"] != nil {
                    let run = run(modifier)
                    (axes.styleOrder, axes.styleMapping) = (names, { ChartValues.color(run($0)) })
                    return
                }
                // The colors alone, the series taking them in turn.
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    // A type alone, by its being written: a type's value doesn't change what's drawn around the chart.
                    if modifier.arguments.keys.contains("type"), modifier.arguments["range"] == nil { return }
                    axes.styleRange = colors
                    return
                }
                // The values alone, Swift Charts' colors in turn by their order.
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    axes.styleOrder = names
                    return
                }
                axes.styleOrder = names
                for (name, color) in zip(names, colors) { axes.styles[name] = color }
            },
            "chartSymbolScale": { axes, modifier in
                let (names, written) = scalePairs(modifier)
                // The shapes by their names, those Swift Charts draws (`ChartValues.chartSymbol`).
                let drawn: Set<String> = ["circle", "square", "triangle", "diamond", "pentagon", "plus", "cross", "asterisk"]
                let shapes: [String] = written.compactMap { item in
                    guard case .symbol(let symbol) = item, drawn.contains(symbol.name) else { return nil }
                    return symbol.name
                }
                if modifier.layoutContent["mapping"] != nil {
                    let run = run(modifier)
                    axes.symbolOrder = names
                    axes.symbolMapping = { name in
                        if case .symbol(let symbol) = run(name) { symbol.name } else { nil }
                    }
                    return
                }
                // The shapes alone, values taking them in turn; the values alone, Swift Charts' shapes by their order.
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    axes.symbolRange = shapes
                    return
                }
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    axes.symbolOrder = names
                    return
                }
                let pairs = Array(zip(names, shapes))
                axes.symbolOrder = pairs.map(\.0)
                for (name, shape) in pairs { axes.symbols[name] = shape }
            },
            "chartLineStyleScale": { axes, modifier in
                let (names, written) = scalePairs(modifier)
                let styles = written.compactMap { ChartValues.strokeStyle($0) }
                if modifier.layoutContent["mapping"] != nil {
                    let run = run(modifier)
                    (axes.lineStyleOrder, axes.lineStyleMapping) = (names, { ChartValues.strokeStyle(run($0)) })
                    return
                }
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    axes.lineStyleRange = styles
                    return
                }
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    axes.lineStyleOrder = names
                    return
                }
                let pairs = Array(zip(names, styles))
                axes.lineStyleOrder = pairs.map(\.0)
                for (name, style) in pairs { axes.lineStyles[name] = style }
            },
            "chartSymbolSizeScale": { axes, modifier in
                let (names, written) = scalePairs(modifier)
                let sizes = written.compactMap { ChartValues.number($0).map(Double.init) }
                if modifier.layoutContent["mapping"] != nil {
                    let run = run(modifier)
                    (axes.sizeOrder, axes.sizeMapping) = (names, { ChartValues.number(run($0)).map(Double.init) })
                    return
                }
                if modifier.arguments.keys.contains("type"), modifier.arguments["domain"] == nil,
                    modifier.arguments["range"] == nil
                {
                    return
                }
                // Numbers, or none given: sizes from the range's low to its high.
                if case .numbers(let domain)? = ChartDomain(modifier.arguments["domain"]), let low = sizes.min(),
                    let high = sizes.max()
                {
                    (axes.sizeRange, axes.sizeDomain) = (low...high, domain)
                    return
                }
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil, let low = sizes.min(),
                    let high = sizes.max()
                {
                    axes.sizeRange = low...high
                    return
                }
                // The names alone, sizes by their order, as names are sized with no scale.
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    axes.sizeOrder = names
                    return
                }
                let pairs = Array(zip(names, sizes))
                axes.sizeOrder = pairs.map(\.0)
                for (name, size) in pairs { axes.sizes[name] = size }
            },
            "chartXAxisLabel": { axes, modifier in axes.xTitle = Self.title(modifier) },
            "chartYAxisLabel": { axes, modifier in axes.yTitle = Self.title(modifier) },
        ]
    }

    /// `0...4`, `[start, end]` or categories in order.
    package enum ChartDomain {
        case numbers(ClosedRange<Double>)
        case dates(ClosedRange<Date>)
        case categories([String])
        /// `.automatic(includesZero: false)`.
        case automatic(includesZero: Bool)

        package init?(_ value: ChartValue?) {
            if let includesZero = ChartValues.automaticDomain(value) {
                self = .automatic(includesZero: includesZero)
                return
            }
            guard case .array(let items)? = value, !items.isEmpty else { return nil }
            let data = items.compactMap { Plots.datum($0) }
            guard data.count == items.count else { return nil }
            let numbers = data.compactMap { if case .number(let n) = $0 { n } else { nil } }
            let dates = data.compactMap { if case .date(let d) = $0 { d } else { nil } }
            let texts = data.compactMap { if case .text(let t) = $0 { t } else { nil } }
            if let low = numbers.min(), let high = numbers.max(), numbers.count == data.count {
                self = .numbers(low...high)
            } else if let low = dates.min(), let high = dates.max(), dates.count == data.count {
                self = .dates(low...high)
            } else if texts.count == data.count {
                self = .categories(texts)
            } else {
                return nil
            }
        }
    }

    /// `.chartXAxis { AxisMarks(…) { AxisGridLine(); AxisValueLabel(…) } }`
    /// and its y counterpart, handed down to the charts under them. A chart
    /// builds them itself: marks that depend on their value need to know
    /// what the axis plots, and only the chart's marks say.
    package struct ChartAxes: Sendable {
        package var x: [ChartNode]?
        /// The card's text's three levels where it reads on a background or a field (`ReadableOn`), which the engine's
        /// marks take as Swift Charts' take the foreground style's (`EngineChart.markColor`); nil on the plain panel.
        package var ink: [Color]?
        /// `chartOverlay`, `chartBackground` and `chartGesture`, in the order written, for the engine to draw
        /// with its own proxy; and `chartPlotStyle`'s plot.
        package var overlays: [ChartLayer] = []
        package var plotStyle: ChartNode?
        /// `chartXScale(domain: .automatic(includesZero: false))` and y's: whether the scale takes in 0, as it does
        /// unless the card says.
        package var xIncludesZero = true
        package var yIncludesZero = true
        /// `chartXAxisStyle { axis in … }` and y's: each axis's area, as large as the plot, its modifiers.
        package var axisStyles: [ChartNode] = []
        /// `chartXSelection(range:)`'s and `chartYSelection(range:)`'s bindings.
        package var xRangeSelection: ChartValue?
        package var yRangeSelection: ChartValue?
        package var y: [ChartNode]?
        /// Number domains given with chartXScale and chartYScale.
        package var xDomain: ClosedRange<Double>?
        package var yDomain: ClosedRange<Double>?
        /// A date domain given with chartXScale: how far the engine's x reaches.
        package var xDates: ClosedRange<Date>?
        /// Scale types given with those domains, as written: log and the like, for Swift Charts to take.
        package var xType: ChartValue?
        package var yType: ChartValue?
        /// Whether the type is log, where nothing sits at zero or below.
        package var xLog = false
        package var yLog = false
        /// `range: .plotDimension(…)`: room left at the plot's start and end along x and y, in points.
        package var xPadding: (Double, Double)?
        package var yPadding: (Double, Double)?
        /// `chartYScale(type:)` other than linear, as the engine lays y out.
        package var yWarp: ScaleWarp?
        package var xWarp: ScaleWarp?
        /// Scrolling as the card asks; unasked, the chart decides by what fits.
        package var scroll: Axis.Set?
        package var xVisible: Double?
        package var yVisible: Double?
        package var xStart: ChartValue?
        package var yStart: ChartValue?
        /// `.chartScrollPosition(x: $position)`'s binding, and y's.
        package var xPosition: ChartValue?
        package var yPosition: ChartValue?
        /// `.chartScrollTargetBehavior(.valueAligned(…))`: where scrolling comes to rest.
        package var scrollTarget: ChartScrollTarget?
        /// `.chartXSelection(value: $picked)`'s binding.
        package var xSelection: ChartValue?
        /// Whether the chart ticks as a held finger moves on to another point (`EngineChartView.selectionTicks`): not where the
        /// card plays its own haptic for it (`.sensoryFeedback` on the chart), as Swift Charts plays none.
        package var selectionTicks = true
        package var ySelection: ChartValue?
        package var angleSelection: ChartValue?
        /// `chartForegroundStyleScale(domain:range:)`'s colors, by series name.
        package var styles: [String: Color] = [:]
        /// `chartForegroundStyleScale(range:)`: the colors series take in turn, in place of Swift Charts' own.
        package var styleRange: [Color] = []
        /// `chartSymbolScale`, `chartLineStyleScale`, `chartSymbolSizeScale`: each value's shape (its name),
        /// stroke and size; numbers' sizes from `sizeRange`'s low to its high, over `sizeDomain` where given.
        package var symbols: [String: String] = [:]
        package var lineStyles: [String: StrokeStyle] = [:]
        package var sizes: [String: Double] = [:]
        package var sizeRange: ClosedRange<Double>?
        package var sizeDomain: ClosedRange<Double>?
        /// `chartLegend(.hidden)` and the like.
        package var legend: Visibility = .automatic
        /// `chartLegend(position: .bottom) { HStack { … } }`: views in place of the entries.
        package var legendContent: ChartViews?
        /// `chartLegend(position: .top, alignment: .center, spacing: 12)`.
        package var legendPosition = "automatic"
        package var legendAlignment: Alignment?
        package var legendSpacing: Double?
        /// `chartXAxis(.hidden)`, `chartYAxis(.hidden)`.
        package var xHidden = false
        package var yHidden = false
        /// `chartXAxisLabel("Day")`, `chartYAxisLabel("Steps", position: .leading)`.
        package var xTitle: Title?
        package var yTitle: Title?

        /// An axis's title: what's written, where ("automatic", "top", "leading", …) and how far off.
        package struct Title: Sendable {
            package var text: String
            package var position: String
            package var alignment: Alignment?
            package var spacing: Double?
            /// Views written for it in place of text: `chartXAxisLabel { Label("Day", systemImage: "sun.max") }`.
            package var content: ChartViews?
        }

        /// A scale's values in the order it takes them, written alone (`chartSymbolScale(domain: ["B", "A"])`) or
        /// with a mapping: its colors, shapes, strokes or sizes in turn by that order, values it doesn't name after.
        package var styleOrder: [String] = []
        package var symbolOrder: [String] = []
        package var lineStyleOrder: [String] = []
        package var sizeOrder: [String] = []
        /// `chartSymbolScale(range:)`, `chartLineStyleScale(range:)`: the shapes and strokes values take in turn.
        package var symbolRange: [String] = []
        package var lineStyleRange: [StrokeStyle] = []
        /// A scale's `mapping:`, the card's closure run for a value where it's drawn: its color, shape (by name),
        /// stroke or size; nil where it gives none.
        package var styleMapping: (@Sendable (String) -> Color?)?
        package var symbolMapping: (@Sendable (String) -> String?)?
        package var lineStyleMapping: (@Sendable (String) -> StrokeStyle?)?
        package var sizeMapping: (@Sendable (String) -> Double?)?

        /// Where a value stands among a scale's: its place in `order`, else after those in the order values come
        /// (`seen`, which holds it).
        package static func place(_ value: String, in seen: [String], order: [String]) -> Int {
            if let at = order.firstIndex(of: value) { return at }
            return order.count + (seen.filter { !order.contains($0) }.firstIndex(of: value) ?? 0)
        }

        /// Values in the order a scale takes them: those it names first, in its order, the others as they came.
        package static func ordered(_ seen: [String], by order: [String]) -> [String] {
            order.filter(seen.contains) + seen.filter { !order.contains($0) }
        }

        /// A value's shape (`symbol(by:)`): the scale's for it, else its place's among the shapes in turn, the
        /// scale's (`range:`) or Swift Charts'.
        package func symbol(of value: String, seen: [String]) -> PointSymbol {
            if let name = symbols[value] ?? symbolMapping?(value), let shape = PointSymbol(rawValue: name) {
                return shape
            }
            let place = Self.place(value, in: seen, order: symbolOrder)
            if !symbolRange.isEmpty, let shape = PointSymbol(rawValue: symbolRange[place % symbolRange.count]) {
                return shape
            }
            return PointSymbol.order[place % PointSymbol.order.count]
        }

        /// A value's stroke (`lineStyle(by:)`) where the scale gives one: for it, or its place's among the
        /// scale's strokes in turn; nil for Swift Charts' dashes at its place (`lineStylePlace`).
        package func lineStyle(of value: String, seen: [String]) -> StrokeStyle? {
            if let style = lineStyles[value] ?? lineStyleMapping?(value) { return style }
            guard !lineStyleRange.isEmpty else { return nil }
            return lineStyleRange[Self.place(value, in: seen, order: lineStyleOrder) % lineStyleRange.count]
        }

        package func lineStylePlace(of value: String, seen: [String]) -> Int {
            Self.place(value, in: seen, order: lineStyleOrder)
        }

        /// A named value's size (`symbolSize(by:)`) where the scale gives one.
        package func size(of name: String) -> Double? { sizes[name] ?? sizeMapping?(name) }
    }

    extension EnvironmentValues {
        @Entry package var chartAxes = ChartAxes()
    }

    package enum ChartAxis {
        /// What an axis plots, which decides how its values read.
        package enum Kind {
            case numbers, dates, categories

            /// The first plotted value of the arguments named, in the marks.
            package init?(marks: [ChartNode], arguments names: [String]) {
                let value = marks.lazy.flatMap { mark in names.compactMap { mark.arguments[$0] } }
                    .compactMap { value -> Plots.Datum? in
                        guard case .symbol(let symbol) = value, symbol.name == "value" else { return nil }
                        return Plots.datum(symbol.arguments["value"]) ?? Plots.binRange(symbol.arguments["value"])?.low
                    }
                    .first
                switch value {
                case .number?: self = .numbers
                case .date?: self = .dates
                case .text?: self = .categories
                // A function plot runs over numbers, both ways.
                case nil:
                    guard marks.contains(where: ChartFunction.holds) else { return nil }
                    self = .numbers
                }
            }
        }

    }

    extension ChartScrollTarget {
        package init?(_ value: ChartValue?) {
            guard case .symbol(let behavior)? = value, behavior.name == "valueAligned",
                let step = Self.step(unit: behavior.arguments["unit"], matching: behavior.arguments["matching"])
            else { return nil }
            self.step = step
            if case .symbol(let major)? = behavior.arguments["majorAlignment"] {
                page = major.name == "page"
                self.major = Self.step(
                    unit: major.name == "unit" ? major.arguments["unit"] : nil,
                    matching: major.name == "matching" ? major.arguments["components"] : nil
                )
            }
            if case .symbol(let limit)? = behavior.arguments["limitBehavior"] { self.limit = limit.name }
        }

        private static func step(unit: ChartValue?, matching: ChartValue?) -> Step? {
            if let unit = ChartValues.number(unit) { return .unit(Double(unit)) }
            guard case .object(let fields)? = matching else { return nil }
            var parts = DateComponents()
            for (name, value) in fields {
                guard let number = value.number.map({ Int($0) }) else { continue }
                switch name {
                case "year": parts.year = number
                case "month": parts.month = number
                case "day": parts.day = number
                case "hour": parts.hour = number
                case "minute": parts.minute = number
                case "second": parts.second = number
                case "weekday": parts.weekday = number
                case "weekOfYear": parts.weekOfYear = number
                default: break
                }
            }
            return .matching(parts)
        }

        /// Where a scroll let go `velocity` points a millisecond, coasting to `value`, comes to rest, as Health's
        /// charts settle (HKGraphZoomLevelConfiguration `_snappingStartDateWithStartDate:velocity:…`): let go still,
        /// on the step nearest; moving, on the next step the way it goes; flicked (1.5), on the larger step's next
        /// that way, or one step further past a fast flick (3.2); at most a page from where it started for `.page`.
        /// Dates in seconds since 1970.
        package func settle(_ value: Double, from: Double, page: Double, velocity: Double, calendar: Calendar) -> Double {
            let within = { (value: Double) in self.page ? min(max(value, from - page), from + page) : value }
            let value = within(value)
            let speed = abs(velocity)
            guard speed >= 0.01 else { return Self.nearest(value, step, calendar: calendar) }
            let ahead = velocity > 0
            if speed > 1.5, let major { return within(Self.next(value, major, ahead: ahead, calendar: calendar)) }
            var settled = Self.next(value, step, ahead: ahead, calendar: calendar)
            if speed > 3.2 { settled = Self.next(settled, step, ahead: ahead, strictly: true, calendar: calendar) }
            let kept = within(settled)
            // Held to a page, on the step nearest where that stops it.
            return kept == settled ? settled : Self.nearest(kept, step, calendar: calendar)
        }

        /// The step at or past `value` the way a scroll goes (later `ahead`), past it only if `strictly`.
        private static func next(
            _ value: Double,
            _ step: Step,
            ahead: Bool,
            strictly: Bool = false,
            calendar: Calendar
        ) -> Double {
            switch step {
            case .unit(let unit):
                guard unit > 0 else { return value }
                let at = value / unit
                let whole = ahead ? at.rounded(.up) : at.rounded(.down)
                return (strictly && whole == at ? whole + (ahead ? 1 : -1) : whole) * unit
            case .matching(let parts):
                let date = Date(timeIntervalSince1970: value)
                if !strictly, Self.on(date, parts, calendar: calendar) { return value }
                let found = calendar.nextDate(
                    after: date,
                    matching: parts,
                    matchingPolicy: .nextTime,
                    direction: ahead ? .forward : .backward
                )
                return found?.timeIntervalSince1970 ?? value
            }
        }

        private static func nearest(_ value: Double, _ step: Step, calendar: Calendar) -> Double {
            switch step {
            case .unit(let unit):
                return unit > 0 ? (value / unit).rounded() * unit : value
            case .matching(let parts):
                let date = Date(timeIntervalSince1970: value)
                let after = calendar.nextDate(after: date, matching: parts, matchingPolicy: .nextTime)
                let before = calendar.nextDate(after: date, matching: parts, matchingPolicy: .nextTime, direction: .backward)
                let near = [after, before].compactMap { $0 }.min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }
                // On a step already, it stays.
                if Self.on(date, parts, calendar: calendar) { return value }
                return near?.timeIntervalSince1970 ?? value
            }
        }

        /// Whether `date` is a step: the components match and those finer than them are 0, as `DateComponents(hour:
        /// 0)` is midnight, not 12:30 AM.
        private static func on(_ date: Date, _ parts: DateComponents, calendar: Calendar) -> Bool {
            let just = date.addingTimeInterval(-0.001)
            let first = calendar.nextDate(after: just, matching: parts, matchingPolicy: .nextTime)
            return first.map { abs($0.timeIntervalSince(date)) < 0.0005 } ?? false
        }

        /// Steps at the start of each calendar `unit`: midnight for days, the week's first day, the first of a month.
        package static func starts(of unit: Calendar.Component, calendar: Calendar = .current) -> ChartScrollTarget {
            var parts = DateComponents()
            switch unit {
            case .second: parts.nanosecond = 0
            case .minute: parts.second = 0
            case .hour: parts.minute = 0
            case .weekOfYear, .weekOfMonth: (parts.weekday, parts.hour) = (calendar.firstWeekday, 0)
            case .month: (parts.day, parts.hour) = (1, 0)
            case .year: (parts.month, parts.day, parts.hour) = (1, 1, 0)
            default: parts.hour = 0
            }
            return ChartScrollTarget(step: .matching(parts))
        }

    }

    /// What `chartOverlay`, `chartBackground` or `chartGesture` puts with a chart: its content, given the proxy,
    /// where it goes and how it's aligned.
    package struct ChartLayer {
        package enum Place { case over, behind, plot }
        package var content: ChartViews?
        package var alignment: Alignment
        package var place: Place

        package init(_ modifier: ChartModifier, place: Place) {
            content = modifier.views["content"]
            alignment = ChartValues.alignment(modifier.arguments["alignment"]) ?? (place == .plot ? .topLeading : .center)
            self.place = place
        }
    }

    /// A chart overlay's content, evaluated with the chart's proxy as data: `plotSize`, `plotFrame`, and each
    /// axis as the values at its two ends, so that `position(forX:)` and `position(forY:)` map values linearly,
    /// as ChartProxy does for number and date scales (CardRuntime's Evaluation+ChartProxy).
    package struct ChartOverlayView: View {
        package var content: ChartViews?
        package var proxy: ChartValue

        package init(content: ChartViews?, proxy: ChartValue) {
            (self.content, self.proxy) = (content, proxy)
        }

        package var body: some View {
            content?.make(proxy) ?? AnyView(EmptyView())
        }

        /// An axis's two ends as numbers and, where it reads them, dates: the same values two ways, so
        /// position(forX:) takes a date on the dates and a number on the numbers, as the chart plots them.
        package typealias Ends = (start: Double, end: Double, dates: (Double, Double)?)

        package static func ends(numbers: (Double?, Double?), dates: (Date?, Date?)) -> Ends? {
            guard let start = numbers.0, let end = numbers.1 else { return nil }
            let dated = dates.0.flatMap { first in
                dates.1.map { (first.timeIntervalSince1970, $0.timeIntervalSince1970) }
            }
            return (start, end, dated)
        }

        /// The proxy as data; `plotAreaSize` and `plotAreaFrame` too, iOS 16's names for `plotSize` and `plotFrame`,
        /// and each axis's names where it holds names (`xDomain(dataType: String.self)`).
        package static func value(
            size: CGSize,
            frame: CGRect,
            names: ([String], [String]) = ([], []),
            x: Ends?,
            y: Ends?
        ) -> ChartValue {
            func scale(_ ends: Ends?, length: CGFloat) -> ChartValue {
                guard let ends else { return .null }
                var fields: [String: ChartValue] = [
                    "start": .number(ends.start), "end": .number(ends.end), "length": .number(length),
                ]
                if let dates = ends.dates {
                    (fields["startDate"], fields["endDate"]) = (.number(dates.0), .number(dates.1))
                }
                return .object(fields)
            }
            let plotSize = ChartValue.object(["width": .number(size.width), "height": .number(size.height)])
            let plotFrame = ChartValue.symbol(
                ChartSymbol(
                    type: "CGRect",
                    name: "CGRect",
                    arguments: [
                        "x": .number(frame.minX), "y": .number(frame.minY), "width": .number(frame.width),
                        "height": .number(frame.height),
                    ]
                )
            )
            return .object([
                "plotSize": plotSize, "plotAreaSize": plotSize, "plotFrame": plotFrame, "plotAreaFrame": plotFrame,
                "x": scale(x, length: size.width),
                "y": scale(y, length: size.height),
                "xNames": .array(names.0.map(ChartValue.string)), "yNames": .array(names.1.map(ChartValue.string)),
            ])
        }
    }
#endif
