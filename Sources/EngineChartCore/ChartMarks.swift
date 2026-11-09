#if canImport(Charts)
    import Charts
    public import SwiftUI

    extension ChartTables {
        static let standardMarks: [String: Mark] = {
            let mark: Mark = { node in MarkShape(node: node).content }
            let names = ["BarMark", "LineMark", "AreaMark", "PointMark", "RuleMark", "RectangleMark"]
            return Dictionary(uniqueKeysWithValues: names.map { ($0, mark) }).merging(["SectorMark": sector]) { $1 }
        }()

        /// A slice sized by its value; nothing when the value isn't a number.
        private static let sector: Mark = { node in
            guard case .symbol(let value)? = node.arguments["angle"], value.name == "value",
                let angle = value.arguments["value"]?.number
            else { return nil }
            let label = ChartValues.string(value.arguments["label"]) ?? ""
            return AnyChartContent(
                erasing: SectorMark(
                    angle: .value(label, angle),
                    innerRadius: ChartValues.markDimension(node.arguments["innerRadius"]),
                    outerRadius: ChartValues.markDimension(node.arguments["outerRadius"]),
                    angularInset: ChartValues.number(node.arguments["angularInset"])
                )
            )
        }

        static let standardMarkModifiers: [String: MarkModifier] = [
            "foregroundStyle": { mark, modifier in
                if let style = ChartValues.shapeStyle(modifier.arguments["style"]) {
                    return AnyChartContent(erasing: mark.foregroundStyle(style))
                }
                guard let series = Plots([modifier.arguments["by"]]) else { return mark }
                return series.accept(SeriesStyle(mark: mark))
            },
            "position": { mark, modifier in
                guard let group = Plots([modifier.arguments["by"]]) else { return mark }
                return group.accept(SidePosition(mark: mark))
            },
            "offset": { mark, modifier in
                let number = { (name: String) in ChartValues.number(modifier.arguments[name]).map { CGFloat($0) } }
                if case .symbol(let size)? = modifier.arguments["offset"] {
                    return AnyChartContent(
                        erasing: mark.offset(x: ChartValues.number(size.arguments["width"]) ?? 0, y: ChartValues.number(size.arguments["height"]) ?? 0)
                    )
                }
                switch (number("xStart") ?? number("xEnd"), number("yStart") ?? number("yEnd")) {
                case (nil, nil): return AnyChartContent(erasing: mark.offset(x: number("x") ?? 0, y: number("y") ?? 0))
                case (nil, _?): return AnyChartContent(erasing: mark.offset(x: number("x") ?? 0, yStart: number("yStart") ?? 0, yEnd: number("yEnd") ?? 0))
                case (_?, nil): return AnyChartContent(erasing: mark.offset(xStart: number("xStart") ?? 0, xEnd: number("xEnd") ?? 0, y: number("y") ?? 0))
                case (_?, _?):
                    return AnyChartContent(
                        erasing: mark.offset(
                            xStart: number("xStart") ?? 0, xEnd: number("xEnd") ?? 0, yStart: number("yStart") ?? 0, yEnd: number("yEnd") ?? 0
                        )
                    )
                }
            },
            "zIndex": { mark, modifier in AnyChartContent(erasing: mark.zIndex(modifier.arguments["value"]?.number ?? 0)) },
            "shadow": { mark, modifier in
                AnyChartContent(
                    erasing: mark.shadow(
                        color: ChartValues.color(modifier.arguments["color"]) ?? .black.opacity(0.33),
                        radius: ChartValues.number(modifier.arguments["radius"]) ?? 0,
                        x: ChartValues.number(modifier.arguments["x"]) ?? 0, y: ChartValues.number(modifier.arguments["y"]) ?? 0
                    )
                )
            },
            "blur": { mark, modifier in AnyChartContent(erasing: mark.blur(radius: ChartValues.number(modifier.arguments["radius"]) ?? 0)) },
            "clipShape": { mark, modifier in
                guard let shape = ChartValues.shape(modifier.arguments["shape"]) else { return mark }
                return AnyChartContent(erasing: mark.clipShape(shape))
            },
            "compositingLayer": { mark, _ in AnyChartContent(erasing: mark.compositingLayer()) },
            "accessibilityLabel": { mark, modifier in
                AnyChartContent(erasing: mark.accessibilityLabel(ChartValues.string(modifier.arguments["label"]) ?? ""))
            },
            "accessibilityValue": { mark, modifier in
                AnyChartContent(erasing: mark.accessibilityValue(ChartValues.string(modifier.arguments["value"]) ?? ""))
            },
            "accessibilityIdentifier": { mark, modifier in
                AnyChartContent(erasing: mark.accessibilityIdentifier(ChartValues.string(modifier.arguments["identifier"]) ?? ""))
            },
            "accessibilityHidden": { mark, modifier in
                AnyChartContent(erasing: mark.accessibilityHidden(modifier.arguments["hidden"]?.isTruthy ?? true))
            },
            "opacity": { mark, modifier in
                AnyChartContent(erasing: mark.opacity(modifier.arguments["value"]?.number ?? 1))
            },
            "cornerRadius": { mark, modifier in
                AnyChartContent(erasing: mark.cornerRadius(ChartValues.number(modifier.arguments["radius"]) ?? 0))
            },
            "lineStyle": { mark, modifier in
                if let series = Plots([modifier.arguments["by"]]) { return series.accept(LineStyleBy(mark: mark)) }
                guard let style = ChartValues.strokeStyle(modifier.arguments["style"]) else { return mark }
                return AnyChartContent(erasing: mark.lineStyle(style))
            },
            "interpolationMethod": { mark, modifier in
                guard let method = ChartValues.interpolation(modifier.arguments["method"]) else { return mark }
                return AnyChartContent(erasing: mark.interpolationMethod(method))
            },
            "symbol": { mark, modifier in
                // `.symbol { Circle().strokeBorder(…).frame(width: 8, height: 8) }`: that view at each point.
                if let views = modifier.views["content"] {
                    return AnyChartContent(erasing: mark.symbol { HeldViews(views: views) })
                }
                if let series = Plots([modifier.arguments["by"]]) { return series.accept(SymbolBy(mark: mark)) }
                guard let symbol = ChartValues.chartSymbolShape(modifier.arguments["symbol"]) else { return mark }
                return AnyChartContent(erasing: mark.symbol(symbol))
            },
            // The engine's own (`joined`, `blendMode`): Swift Charts draws the marks apart, each laid over those before.
            "joined": { mark, _ in mark },
            "blendMode": { mark, _ in mark },
            "annotationKnockout": { mark, _ in mark },
            "alignsMarkStylesWithPlotArea": { mark, modifier in
                AnyChartContent(
                    erasing: mark.alignsMarkStylesWithPlotArea(modifier.arguments["aligns"]?.isTruthy ?? true)
                )
            },
            "annotation": { mark, modifier in
                let views = modifier.views["content"]
                return AnyChartContent(
                    erasing: mark.annotation(
                        position: ChartValues.annotationPosition(modifier.arguments["position"]),
                        alignment: ChartValues.alignment(modifier.arguments["alignment"]) ?? .center,
                        spacing: ChartValues.number(modifier.arguments["spacing"]),
                        // Kept whole inside the chart: a value over the last
                        // point isn't cut off at the edge, and one over a
                        // rule that runs the plot's height doesn't draw above
                        // the chart, over what's there.
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                    ) { HeldViews(views: views) }
                )
            },
            "symbolSize": { mark, modifier in
                if let series = Plots([modifier.arguments["by"]]) { return series.accept(SymbolSizeBy(mark: mark)) }
                return AnyChartContent(erasing: mark.symbolSize(ChartValues.number(modifier.arguments["size"]) ?? 30))
            },
        ]
    }

    /// A Chart of its marks as written (`ChartNode`s: `BarMark`, `LineMark`… and what holds them), drawn by the
    /// engine (`chartEngine`, the default) or by Swift Charts; the chart's modifiers are the view's (`chartXScale`,
    /// `chartXAxis`…, `ChartTables.chartViewModifiers`).
    public struct ChartView: View {
        var marks: [ChartNode]

        /// A chart of `content`: its marks, and what holds them (`ForEach`).
        public init(content: [ChartNode]) {
            marks = ChartMarkFacts.drawn(content)
        }
        @Environment(\.chartAxes) private var axes
        @Environment(\.chartDrawsIntoImage) private var drawsIntoImage
        /// False where WidgetKit draws the card: the engine's chart drawn as into an image (EngineStill).
        @Environment(\.chartHostsUIKitViews) private var hostsUIKitViews
        /// Drawn as an image, in one pass: measured as it's laid out, nothing written as it's drawn (EngineChartStill);
        /// always off iOS, where the engine's views aren't.
        private var still: Bool {
            #if canImport(UIKit) && !os(watchOS)
                drawsIntoImage || !hostsUIKitViews
            #else
                true
            #endif
        }
        /// The colors of the text where the chart reads on a background or a field.
        @Environment(\.chartInk) private var ink
        /// Its size, to tell how many categories fit along each axis.
        @State private var size = CGSize.zero

        /// Swift Charts' range for a padding, none its own.
        static func plotRange(_ padding: (Double, Double)?) -> PlotDimensionScaleRange {
            .plotDimension(startPadding: padding?.0 ?? 0, endPadding: padding?.1 ?? 0)
        }
        /// The widest name of a category along x, as the axis writes it.
        @State private var nameWidth = 0.0
        /// Where the engine's marks stand, for their annotations.
        @State private var place = EnginePlace()

        /// The least room a category takes along an axis to read: its bar
        /// and a word under it. Along x, wider where its name is.
        static let band = 28.0

        @Environment(\.chartEngine) private var engine
        @Environment(\.dynamicTypeSize) private var typeSize

        public var body: some View {
            // The engine draws every chart (docs/chart-engine.md §7); Swift Charts only where a lab asks it to,
            // to set the two side by side. Into an image too, and where WidgetKit draws: its views drawn there as
            // they open (EngineStill).
            if engine, EnginePie.holds(marks) {
                ComfortableChart(rows: 0) { EnginePie(marks: marks, axes: engineAxes(axes)) }
                    .modifier(EngineLayers(layers: axes.overlays, place: place, dates: false))
            } else if engine {
                // `chartPlotStyle`'s plot behind the marks, as high as it says (the x axis's labels under it).
                let height = EnginePlotStyle.height(axes.plotStyle)
                    .map { CGFloat($0 + (axes.xHidden ? 0 : PlotScene.axisHeight)) }
                // As high as reads well where it's offered all there is, its titles and legend in that, as
                // Swift Charts' are on the Swift Charts path.
                ComfortableChart(rows: Self.categories(marks, "y")) {
                    EngineChartFrame(marks: marks, axes: axes, place: place) {
                        ZStack {
                            if still {
                                // Drawn into an image, in one pass, nothing measured after it's laid out: the
                                // room it's given read as it's laid out, its names measured at once.
                                GeometryReader { room in
                                    let names = Self.widestName(marks, typeSize: typeSize)
                                    drawnByEngine(scrolled(axes, size: room.size, nameWidth: names))
                                }
                                .frame(height: height)
                            } else if size == .zero, axes.scroll == nil,
                                Self.categories(marks, "x") + Self.categories(marks, "y") > 0
                            {
                                // Categories that may not all fit wait for the room to tell how many scroll.
                                Color.clear
                            } else {
                                drawnByEngine(scrolled(axes)).frame(height: height)
                            }
                        }
                        .onGeometryChange(for: CGSize.self) {
                            $0.size
                        } action: {
                            if !still { size = $0 }
                        }
                        .background { if !still { measuredNames } }
                    }
                }
                .modifier(
                    EngineLayers(
                        layers: axes.overlays,
                        place: place,
                        dates: ChartAxis.Kind(marks: marks, arguments: ["x", "xStart"])
                            .map { $0 == .dates } ?? true,
                        names: (Self.names(marks, "x"), Self.names(marks, "y"))
                    )
                )
            } else {
                swiftCharts
            }
        }

        /// Drawn by Swift Charts.
        @ViewBuilder private var swiftCharts: some View {
            let moving = Scrolling(
                axes: axes,
                columns: Self.categories(marks, "x"),
                rows: Self.categories(marks, "y"),
                size: size,
                column: max(Self.band, nameWidth + 8)
            )
            // An image can't draw a chart that scrolls (the platform's scroll
            // view comes out blank): it shows what the scroll shows at its
            // start, the categories that fit, as an unrolled ScrollView does.
            let marks = drawsIntoImage ? moving.atStart(marks) : marks
            let scrolling = drawsIntoImage ? moving.still : moving
            let labels = PointLabels.points(marks)
            let lines = labels.isEmpty ? [] : PointLabels.lines(marks)
            // A ForEach's marks drawn as plots of many (ChartPiece); every
            // other walk here reads the marks themselves.
            let chart = Chart {
                ForEach(ChartPiece.pieces(marks)) { piece in
                    ChartTables.plottedContent(piece)
                }
            }
            .chartOverlay { proxy in PointLabels(points: labels, lines: lines, proxy: proxy) }
            .modifier(
                ChartRangeSelection(
                    dates: Self.datesAlongX(marks),
                    yDates: Self.datesAlongX(marks, arguments: ["y", "yStart"])
                )
            )
            let axed: AnyView =
                switch (axes.x, axes.y) {
                case (let x?, let y?):
                    AnyView(chart.chartXAxis { axis(x, ["x", "xStart"]) }.chartYAxis { axis(y, ["y", "yStart"]) })
                case (let x?, nil): AnyView(chart.chartXAxis { axis(x, ["x", "xStart"]) })
                case (nil, let y?): AnyView(chart.chartYAxis { axis(y, ["y", "yStart"]) })
                case (nil, nil):
                    // A log scale left to the chart counts its ticks as on
                    // any other ("1.0", "10.0") and drops the one at its
                    // end: these are the powers of ten, the ends read inward.
                    switch (axes.xLog, axes.yLog) {
                    case (true, true):
                        AnyView(
                            chart.chartXAxis { Self.logAxis(marks, "x", across: true) }
                                .chartYAxis { Self.logAxis(marks, "y", across: false) }
                        )
                    case (true, false): AnyView(chart.chartXAxis { Self.logAxis(marks, "x", across: true) })
                    case (false, true): AnyView(chart.chartYAxis { Self.logAxis(marks, "y", across: false) })
                    case (false, false): AnyView(chart)
                    }
                }
            ComfortableChart(rows: Self.categories(marks, "y")) {
                Group {
                    switch (
                        axes.xDomain.map { Self.widened($0, marks, "x", logarithmic: axes.xLog) },
                        axes.yDomain.map { Self.widened($0, marks, "y", logarithmic: axes.yLog) }
                    ) {
                    // In one call with the range where there's one: a domain on its own would undo it.
                    case (let x?, let y?):
                        axed.chartXScale(domain: x, range: Self.plotRange(axes.xPadding), type: axes.xType)
                            .chartYScale(domain: y, range: Self.plotRange(axes.yPadding), type: axes.yType)
                    case (let x?, nil): axed.chartXScale(domain: x, range: Self.plotRange(axes.xPadding), type: axes.xType)
                    case (nil, let y?): axed.chartYScale(domain: y, range: Self.plotRange(axes.yPadding), type: axes.yType)
                    case (nil, nil): axed
                    }
                }
                .modifier(scrolling)
            }
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                size = $0
            }
            .background { measuredNames }
            .preference(
                key: ChartNamesKey.self,
                value: ChartNames(x: Self.names(marks, "x"), y: Self.names(marks, "y"))
            )
        }

        /// x's names, laid out unseen to measure the widest.
        private var measuredNames: some View {
            VStack {
                ForEach(Self.names(marks, "x"), id: \.self) { Text($0).font(.caption2).fixedSize() }
            }
            .fixedSize()
            .hidden()
            .onGeometryChange(for: Double.self) {
                $0.size.width
            } action: {
                nameWidth = $0
            }
        }

        /// The axes the engine draws with: along an axis of more categories than fit, it scrolls through as
        /// many as fit, as Swift Charts' does here (`Scrolling`), unless the card says how it scrolls.
        /// In `size` with names `nameWidth` wide where they're given, else as measured.
        private func scrolled(_ axes: ChartAxes, size: CGSize? = nil, nameWidth: Double? = nil) -> ChartAxes {
            guard axes.scroll == nil else { return axes }
            let moving = Scrolling(
                axes: axes,
                columns: Self.categories(marks, "x"),
                rows: Self.categories(marks, "y"),
                size: size ?? self.size,
                column: max(Self.band, (nameWidth ?? self.nameWidth) + 8)
            )
            guard !moving.scroll.isEmpty else { return axes }
            var axes = axes
            axes.scroll = moving.scroll
            if moving.scroll.contains(.horizontal) { axes.xVisible = axes.xVisible ?? moving.xLength }
            if moving.scroll.contains(.vertical) { axes.yVisible = axes.yVisible ?? moving.yLength }
            return axes
        }

        /// A domain given for an axis, widened to take in every value the
        /// marks plot along it: one that leaves some out draws them past the
        /// plot, over what's around it. On a log scale, where nothing is at
        /// zero or below, one from there starts at the power of ten under the
        /// least value above zero instead, not on it at the plot's edge.
        static func widened(
            _ domain: ClosedRange<Double>,
            _ marks: [ChartNode],
            _ axis: String,
            logarithmic: Bool = false
        ) -> ClosedRange<Double> {
            var low = logarithmic && domain.lowerBound <= 0 ? Double.infinity : domain.lowerBound
            var high = domain.upperBound
            let plotted = Self.plotted(marks, axis)
            if let (least, most) = logarithmic ? plotted.positive : plotted.all {
                (low, high) = (min(low, least), max(high, most))
            }
            if logarithmic, domain.lowerBound <= 0, low.isFinite { low = pow(10, log10(low).rounded(.down)) }
            return min(low, high)...high
        }

        /// The least and most finite number the marks plot along an axis, of all and of those over zero.
        private static func plotted(
            _ marks: [ChartNode],
            _ axis: String
        ) -> (all: (Double, Double)?, positive: (Double, Double)?) {
            ChartMarkFacts.fact(marks, "plotted." + axis) {
                var all: (Double, Double)?
                var positive: (Double, Double)?
                func walk(_ nodes: [ChartNode]) {
                    for node in nodes {
                        for argument in [axis, axis + "Start", axis + "End"] {
                            if case .symbol(let symbol)? = node.arguments[argument], symbol.name == "value",
                                case .number(let value)? = Plots.datum(symbol.arguments["value"]), value.isFinite
                            {
                                all = (min(all?.0 ?? value, value), max(all?.1 ?? value, value))
                                if value > 0 {
                                    positive = (min(positive?.0 ?? value, value), max(positive?.1 ?? value, value))
                                }
                            }
                        }
                        for children in node.content.values { walk(children) }
                    }
                }
                walk(marks)
                return (all, positive)
            }
        }

        /// Ticks at the powers of ten the marks' values along an axis span,
        /// labelled as numbers are written; along x the first and last read
        /// from the plot's edges inward, not cut off past them.
        static func logAxis(_ marks: [ChartNode], _ axis: String, across: Bool) -> some AxisContent {
            AxisMarks(values: powers(marks, axis)) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(
                    anchor: across
                        ? value.index == 0 ? .topLeading : value.index == value.count - 1 ? .topTrailing : nil
                        : nil
                ) {
                    Text((value.as(Double.self) ?? 0).formatted())
                }
            }
        }

        /// The powers of ten that span the marks' values above zero along an
        /// axis.
        static func powers(_ marks: [ChartNode], _ axis: String) -> [Double] {
            var low = Double.infinity
            var high = 0.0
            func walk(_ nodes: [ChartNode]) {
                for node in nodes {
                    for argument in [axis, axis + "Start", axis + "End"] {
                        if case .symbol(let symbol)? = node.arguments[argument], symbol.name == "value",
                            case .number(let value)? = Plots.datum(symbol.arguments["value"]), value.isFinite, value > 0
                        {
                            low = min(low, value)
                            high = max(high, value)
                        }
                    }
                    for children in node.content.values { walk(children) }
                }
            }
            walk(marks)
            guard low <= high else { return [] }
            return (Int(log10(low).rounded(.down))...Int(log10(high).rounded(.up))).map { pow(10, Double($0)) }
        }

        /// How many categories the marks plot along an axis.
        static func categories(_ marks: [ChartNode], _ argument: String) -> Int {
            names(marks, argument).count
        }

        /// The categories the marks plot along an axis, in the order the
        /// chart places them: as they first come.
        static func names(_ marks: [ChartNode], _ argument: String) -> [String] {
            if argument == "x" { return ChartMarkFacts.survey(marks).xNames }
            if argument == "y" { return ChartMarkFacts.survey(marks).yNames }
            return ChartMarkFacts.fact(marks, "names." + argument) {
                var names: [String] = []
                var seen: Set<String> = []
                func walk(_ nodes: [ChartNode]) {
                    for node in nodes {
                        if let name = category(node, argument), seen.insert(name).inserted { names.append(name) }
                        for children in node.content.values { walk(children) }
                    }
                }
                walk(marks)
                return names
            }
        }

        static func category(_ node: ChartNode, _ argument: String) -> String? {
            guard case .symbol(let symbol)? = node.arguments[argument], symbol.name == "value",
                case .text(let name)? = Plots.datum(symbol.arguments["value"])
            else { return nil }
            return name
        }

        private func axis(_ nodes: [ChartNode], _ arguments: [String]) -> AnyAxisContent {
            ChartAxis.content(nodes, kind: ChartAxis.Kind(marks: marks, arguments: arguments))
        }
    }

    /// How a chart scrolls: as the card says, or, unsaid, along an axis of
    /// categories with more than fit it, as many showing as do. The same
    /// modifiers either way, so a chart that comes to scroll as its marks
    /// stream in isn't made anew.
    struct Scrolling: ViewModifier {
        var axes: ChartAxes
        /// Categories along x and y; none along an axis of numbers or dates.
        var columns: Int
        var rows: Int
        var size: CGSize
        /// The room each category takes across.
        var column = ChartView.band
        /// Drawn into an image: it doesn't scroll, and shows only what it
        /// would at its start (`atStart`).
        var isStill = false

        var still: Scrolling {
            var still = self
            still.isStill = true
            return still
        }

        /// How many of `count` categories fit `length`; all of them while
        /// it isn't measured yet.
        private func fitting(_ length: CGFloat, _ count: Int, band: Double = ChartView.band) -> Int {
            length > 0 ? max(1, Int(Double(length) / band)) : count
        }

        var scroll: Axis.Set {
            if isStill { return [] }
            return axes.scroll
                ?? Axis.Set()
                .union(columns > fitting(size.width, columns, band: column) ? .horizontal : [])
                .union(rows > fitting(size.height, rows) ? .vertical : [])
        }

        /// How many categories, or how much of a numeric axis, show at once.
        var xLength: Double? {
            isStill
                ? nil
                : axes.xVisible
                    ?? (columns > 0 ? Double(min(columns, fitting(size.width, columns, band: column))) : nil)
        }

        var yLength: Double? {
            isStill ? nil : axes.yVisible ?? (rows > 0 ? Double(min(rows, fitting(size.height, rows))) : nil)
        }

        /// The marks a scroll at its start shows: along an axis of
        /// categories that scrolls, those from the one it starts at, as many
        /// as fit. Marks at no category (a rule across) stay.
        func atStart(_ marks: [ChartNode]) -> [ChartNode] {
            var marks = marks
            for (argument, axis, length, start) in [
                ("x", Axis.Set.horizontal, xLength, axes.xStart), ("y", .vertical, yLength, axes.yStart),
            ] {
                guard scroll.contains(axis), let length else { continue }
                let names = ChartView.names(marks, argument)
                guard !names.isEmpty else { continue }
                let first: Int =
                    if case .string(let name)? = start { names.firstIndex(of: name) ?? 0 } else { 0 }
                let shown = Set(names[first..<min(names.count, first + max(1, Int(length)))])
                marks = marks.filter { ChartView.category($0, argument).map(shown.contains) ?? true }
            }
            return marks
        }

        func body(content: Content) -> some View {
            content
                .chartScrollableAxes(scroll)
                .modifier(VisibleLength(x: xLength, y: yLength))
                .modifier(ScrollStart(x: axes.xStart, y: axes.yStart))
                .modifier(ScrollPosition(x: axes.xPosition, y: axes.yPosition))
                .modifier(ScrollTargeted(target: axes.scrollTarget))
        }
    }

    /// `.chartScrollTargetBehavior(.valueAligned(…))`, where one is set.
    private struct ScrollTargeted: ViewModifier {
        var target: ChartScrollTarget?

        func body(content: Content) -> some View {
            if let target { content.chartScrollTargetBehavior(target.behavior) } else { content }
        }
    }

    /// `.chartXVisibleDomain(length:)` and its y counterpart, where one is set.
    private struct VisibleLength: ViewModifier {
        var x: Double?
        var y: Double?

        func body(content: Content) -> some View {
            switch (x, y) {
            case (let x?, let y?): content.chartXVisibleDomain(length: x).chartYVisibleDomain(length: y)
            case (let x?, nil): content.chartXVisibleDomain(length: x)
            case (nil, let y?): content.chartYVisibleDomain(length: y)
            case (nil, nil): content
            }
        }
    }

    /// `.chartScrollPosition(initialX:)` and its y counterpart: a category,
    /// a number or a date.
    private struct ScrollStart: ViewModifier {
        var x: ChartValue?
        var y: ChartValue?

        func body(content: Content) -> some View {
            switch (x, y) {
            case (let x?, _): start(content, x: x)
            case (nil, let y?): start(content, y: y)
            case (nil, nil): content
            }
        }

        @ViewBuilder private func start(_ content: Content, x: ChartValue) -> some View {
            switch x {
            case .string(let name): content.chartScrollPosition(initialX: name)
            case .number(let number): content.chartScrollPosition(initialX: number)
            case .date(let date): content.chartScrollPosition(initialX: date)
            default: content
            }
        }

        @ViewBuilder private func start(_ content: Content, y: ChartValue) -> some View {
            switch y {
            case .string(let name): content.chartScrollPosition(initialY: name)
            case .number(let number): content.chartScrollPosition(initialY: number)
            case .date(let date): content.chartScrollPosition(initialY: date)
            default: content
            }
        }
    }

    /// `.chartScrollPosition(x: $position)` and its y counterpart: the
    /// state follows what the chart shows first as it scrolls, and the chart
    /// scrolls where the card sets it. A date unless the property holds a
    /// number or text, as its declaration says.
    private struct ScrollPosition: ViewModifier {
        var x: ChartValue?
        var y: ChartValue?

        func body(content: Content) -> some View {
            switch (x, y) {
            case (let x?, let y?): position(position(content, x, axis: .horizontal), y, axis: .vertical)
            case (let x?, nil): position(content, x, axis: .horizontal)
            case (nil, let y?): position(content, y, axis: .vertical)
            case (nil, nil): AnyView(content)
            }
        }

        private func position(_ content: some View, _ binding: ChartValue, axis: Axis) -> AnyView {
            let value = ChartValues.binding(binding) ?? .constant(.null)
            let kind = ChartValues.bindingKind(binding)
            switch kind {
            case "number":
                let number = Binding<Double>(
                    get: { value.wrappedValue.number ?? 0 }, set: { value.wrappedValue = .number($0) }
                )
                return axis == .horizontal
                    ? AnyView(content.chartScrollPosition(x: number)) : AnyView(content.chartScrollPosition(y: number))
            case "string":
                let text = Binding<String>(
                    get: { ChartValues.string(value.wrappedValue) ?? "" }, set: { value.wrappedValue = .string($0) }
                )
                return axis == .horizontal
                    ? AnyView(content.chartScrollPosition(x: text)) : AnyView(content.chartScrollPosition(y: text))
            default:
                let date = Binding<Date>(
                    get: { ChartValues.date(value.wrappedValue) ?? Date() },
                    set: { value.wrappedValue = ChartValues.moment($0) }
                )
                return axis == .horizontal
                    ? AnyView(content.chartScrollPosition(x: date)) : AnyView(content.chartScrollPosition(y: date))
            }
        }
    }

    /// A chart asked how tall it would be, offered no height or all there is (AutoLayout sharing out spare height,
    /// a scroll view), is no taller than reads well: three quarters of its width, or room for each category down its
    /// side. Past that, bars and lines only stretch, so the height beyond goes to what's around it. Given a height,
    /// `.frame(height: 120)` or a stack's share, it takes it, as Swift Charts' does.
    struct ComfortableChart: Layout {
        var rows: Int

        func most(_ width: CGFloat) -> CGFloat { max(width * 0.75, CGFloat(rows) * 28) }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let chart = subviews.first else { return .zero }
            let size = chart.sizeThatFits(proposal)
            guard proposal.width != nil, proposal.height.map({ !$0.isFinite }) ?? true else { return size }
            return CGSize(width: size.width, height: min(size.height, max(most(size.width), 1)))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }

    extension ChartTables {
        /// A mark with its modifiers; nothing when its values don't plot.
        @MainActor static func chartContent(_ node: ChartNode) -> AnyChartContent {
            guard let mark = ChartTables.marks[node.component]?(node) else { return AnyChartContent(erasing: ChartNothing.content) }
            return modified(mark, node)
        }

        /// The mark with its node's modifiers.
        @MainActor static func modified(_ mark: AnyChartContent, _ node: ChartNode) -> AnyChartContent {
            node.modifiers.reduce(mark) { mark, modifier in
                // `mask { … }`: marks of its own, made as the chart's are.
                if modifier.name == "mask" {
                    let masks = modifier.content["content"] ?? []
                    return AnyChartContent(erasing: mark.mask { ForEach(masks.indices, id: \.self) { chartContent(masks[$0]) } })
                }
                return PointLabels.places(node, modifier) ? mark : ChartTables.markModifiers[modifier.name]?(mark, modifier) ?? mark
            }
        }
    }

    enum ChartNothing {
        @ChartContentBuilder static var content: some ChartContent {}
    }

    /// The mark a node describes, chosen by which of x/xStart/xEnd and
    /// y/yStart/yEnd it was given.
    private struct MarkShape: MarkBuilder {
        let node: ChartNode

        var content: AnyChartContent? {
            let arguments = node.arguments
            let xs =
                arguments["xStart"] != nil
                ? [arguments["xStart"], arguments["xEnd"]] : arguments["x"].map { [$0] } ?? []
            let ys =
                arguments["yStart"] != nil
                ? [arguments["yStart"], arguments["yEnd"]] : arguments["y"].map { [$0] } ?? []
            guard let x = Plots(xs), let y = Plots(ys) else { return nil }
            return build(x: x, y: y)
        }

        /// `series: .value("Line", name)`: which line or area the point is on, by its name.
        private var series: PlottableValue<String>? {
            guard case .symbol(let value)? = node.arguments["series"], value.name == "value" else { return nil }
            return .value(ChartValues.string(value.arguments["label"]) ?? "", ChartValues.string(value.arguments["value"]) ?? "")
        }

        /// `stacking: .unstacked`: series at one x each from zero rather than on top of each other.
        private var stacking: MarkStackingMethod {
            guard case .symbol(let symbol)? = node.arguments["stacking"] else { return .standard }
            switch symbol.name {
            case "normalized": return .normalized
            case "center": return .center
            case "unstacked": return .unstacked
            default: return .standard
            }
        }

        private var width: MarkDimension { dimension("width") }
        private var height: MarkDimension { dimension("height") }

        /// `width: 12`, `.ratio(0.6)`, `.inset(2)`, `.fixed(8)`.
        private func dimension(_ name: String) -> MarkDimension { ChartValues.markDimension(node.arguments[name]) }

        func build<X: Plottable, Y: Plottable>(x: [PlottableValue<X>], y: [PlottableValue<Y>]) -> AnyChartContent? {
            switch (node.component, x.count, y.count) {
            case ("BarMark", 1, 1):
                AnyChartContent(erasing: BarMark(x: x[0], y: y[0], width: width, height: height, stacking: stacking))
            case ("BarMark", 2, 1): AnyChartContent(erasing: BarMark(xStart: x[0], xEnd: x[1], y: y[0], height: height))
            case ("BarMark", 1, 2): AnyChartContent(erasing: BarMark(x: x[0], yStart: y[0], yEnd: y[1], width: width))
            // Plotted one way only: across the whole plot the other.
            case ("BarMark", 1, 0): AnyChartContent(erasing: BarMark(x: x[0], stacking: stacking))
            case ("BarMark", 0, 1): AnyChartContent(erasing: BarMark(y: y[0], stacking: stacking))
            case ("BarMark", 2, 0): AnyChartContent(erasing: BarMark(xStart: x[0], xEnd: x[1]))
            case ("BarMark", 0, 2): AnyChartContent(erasing: BarMark(yStart: y[0], yEnd: y[1]))
            case ("LineMark", 1, 1):
                if let series {
                    AnyChartContent(erasing: LineMark(x: x[0], y: y[0], series: series))
                } else {
                    AnyChartContent(erasing: LineMark(x: x[0], y: y[0]))
                }
            case ("AreaMark", 1, 1):
                if let series {
                    AnyChartContent(erasing: AreaMark(x: x[0], y: y[0], series: series, stacking: stacking))
                } else {
                    AnyChartContent(erasing: AreaMark(x: x[0], y: y[0], stacking: stacking))
                }
            case ("AreaMark", 1, 2):
                if let series {
                    AnyChartContent(erasing: AreaMark(x: x[0], yStart: y[0], yEnd: y[1], series: series))
                } else {
                    AnyChartContent(erasing: AreaMark(x: x[0], yStart: y[0], yEnd: y[1]))
                }
            case ("AreaMark", 2, 1):
                if let series {
                    AnyChartContent(erasing: AreaMark(xStart: x[0], xEnd: x[1], y: y[0], series: series))
                } else {
                    AnyChartContent(erasing: AreaMark(xStart: x[0], xEnd: x[1], y: y[0]))
                }
            case ("PointMark", 1, 1): AnyChartContent(erasing: PointMark(x: x[0], y: y[0]))
            case ("PointMark", 1, 0): AnyChartContent(erasing: PointMark(x: x[0]))
            case ("PointMark", 0, 1): AnyChartContent(erasing: PointMark(y: y[0]))
            case ("RuleMark", 1, 0): AnyChartContent(erasing: RuleMark(x: x[0]))
            case ("RuleMark", 0, 1): AnyChartContent(erasing: RuleMark(y: y[0]))
            case ("RuleMark", 1, 2): AnyChartContent(erasing: RuleMark(x: x[0], yStart: y[0], yEnd: y[1]))
            case ("RuleMark", 2, 1): AnyChartContent(erasing: RuleMark(xStart: x[0], xEnd: x[1], y: y[0]))
            case ("RuleMark", 2, 0): AnyChartContent(erasing: RuleMark(xStart: x[0], xEnd: x[1]))
            case ("RuleMark", 0, 2): AnyChartContent(erasing: RuleMark(yStart: y[0], yEnd: y[1]))
            case ("RectangleMark", 2, 2):
                AnyChartContent(erasing: RectangleMark(xStart: x[0], xEnd: x[1], yStart: y[0], yEnd: y[1]))
            case ("RectangleMark", 2, 1):
                AnyChartContent(erasing: RectangleMark(xStart: x[0], xEnd: x[1], y: y[0], height: height))
            case ("RectangleMark", 1, 2):
                AnyChartContent(erasing: RectangleMark(x: x[0], yStart: y[0], yEnd: y[1], width: width))
            case ("RectangleMark", 1, 1):
                AnyChartContent(erasing: RectangleMark(x: x[0], y: y[0], width: width, height: height))
            case ("RectangleMark", 2, 0): AnyChartContent(erasing: RectangleMark(xStart: x[0], xEnd: x[1]))
            case ("RectangleMark", 1, 0): AnyChartContent(erasing: RectangleMark(x: x[0], width: width))
            case ("RectangleMark", 0, 1): AnyChartContent(erasing: RectangleMark(y: y[0], height: height))
            case ("RectangleMark", 0, 0): AnyChartContent(erasing: RectangleMark(xStart: nil, xEnd: nil, yStart: nil, yEnd: nil))
            case ("RectangleMark", 0, 2): AnyChartContent(erasing: RectangleMark(yStart: y[0], yEnd: y[1]))
            default: nil
            }
        }
    }

    /// `.position(by: .value("Measure", item.kind))`.
    private struct SidePosition: PlotVisitor {
        let mark: AnyChartContent

        func visit<P: Plottable>(_ values: [PlottableValue<P>]) -> AnyChartContent {
            guard let value = values.first else { return mark }
            return AnyChartContent(erasing: mark.position(by: value))
        }
    }

    /// `.symbol(by: .value("Series", item.kind))`.
    private struct SymbolBy: PlotVisitor {
        let mark: AnyChartContent

        func visit<P: Plottable>(_ values: [PlottableValue<P>]) -> AnyChartContent {
            guard let value = values.first else { return mark }
            return AnyChartContent(erasing: mark.symbol(by: value))
        }
    }

    /// `.symbolSize(by: .value("Weight", item.weight))`.
    private struct SymbolSizeBy: PlotVisitor {
        let mark: AnyChartContent

        func visit<P: Plottable>(_ values: [PlottableValue<P>]) -> AnyChartContent {
            guard let value = values.first else { return mark }
            return AnyChartContent(erasing: mark.symbolSize(by: value))
        }
    }

    /// `.lineStyle(by: .value("Series", item.kind))`.
    private struct LineStyleBy: PlotVisitor {
        let mark: AnyChartContent

        func visit<P: Plottable>(_ values: [PlottableValue<P>]) -> AnyChartContent {
            guard let value = values.first else { return mark }
            return AnyChartContent(erasing: mark.lineStyle(by: value))
        }
    }

    /// `.foregroundStyle(by: .value("Series", item.kind))`.
    private struct SeriesStyle: PlotVisitor {
        let mark: AnyChartContent

        func visit<P: Plottable>(_ values: [PlottableValue<P>]) -> AnyChartContent {
            guard let value = values.first else { return mark }
            return AnyChartContent(erasing: mark.foregroundStyle(by: value))
        }
    }

    extension ChartView {
        /// The engine's chart with what's drawn behind it and over it: the plot's style and the axes', the marks'
        /// annotations.
        @ViewBuilder fileprivate func drawnByEngine(_ axes: ChartAxes) -> some View {
            let chart = EngineChart(marks: marks, axes: engineAxes(axes), place: place)
            if still {
                // Drawn as an image, what's behind it and over it drawn with it (EngineChartStill).
                chart
            } else {
                framed(chart, axes)
            }
        }

        /// The chart on screen, its plot's style behind it and its marks' annotations over it, where it says they stand.
        @ViewBuilder private func framed(_ chart: EngineChart, _ axes: ChartAxes) -> some View {
            chart
                .modifier(EngineKnockouts(annotations: EngineAnnotation.of(marks), place: place))
                .background {
                    if let style = axes.plotStyle { EnginePlotStyle(node: style, place: place) }
                    ForEach(axes.axisStyles.indices, id: \.self) { index in
                        EnginePlotStyle(node: EnginePlotStyle.backdrop(axes.axisStyles[index]), place: place)
                    }
                }
                .overlay(alignment: .topLeading) {
                    EngineAnnotations(
                        annotations: EngineAnnotation.of(marks),
                        place: place,
                        ink: EngineChart.markColor(ink: axes.ink)
                    )
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named(EngineLayers.space))
                } action: {
                    if place.chart != $0 { place.chart = $0 }
                }
        }

        /// The axes the engine draws with: the numbers' domains a card wrote each widened to take in every value its
        /// marks plot (`widened`), as on the Swift Charts path, a model's domain narrower than its data meaning its
        /// data in the chart (cards.md); and the colors of what the card reads on, for its marks (`ChartAxes.ink`).
        fileprivate func engineAxes(_ axes: ChartAxes) -> ChartAxes {
            var axes = axes
            axes.ink = ink
            axes.xDomain = axes.xDomain.map { Self.widened($0, marks, "x", logarithmic: axes.xLog) }
            axes.yDomain = axes.yDomain.map { Self.widened($0, marks, "y", logarithmic: axes.yLog) }
            return axes
        }

        /// x's widest name as its axis writes it (the second caption), measured at once: for a chart drawn into an
        /// image, where nothing's measured after it's laid out.
        fileprivate static func widestName(_ marks: [ChartNode], typeSize: DynamicTypeSize) -> Double {
            #if canImport(UIKit) && !os(watchOS)
                let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
                let font = UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: traits)
            #else
                let font = ChartFont.preferredFont(forTextStyle: .caption2)
            #endif
            return names(marks, "x").map {
                Double(ceil(($0 as NSString).size(withAttributes: [.font: font]).width))
            }
            .max() ?? 0
        }
    }
#endif
