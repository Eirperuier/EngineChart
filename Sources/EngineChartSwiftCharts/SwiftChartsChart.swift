#if canImport(Charts) && !NO_SWIFT_CHARTS
    import ChartEngine
    import Charts
    import EngineChartCore
    import SwiftUI

    extension SwiftChartsTables {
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
                guard let series = SwiftPlots([modifier.arguments["by"]]) else { return mark }
                return series.accept(SeriesStyle(mark: mark))
            },
            "position": { mark, modifier in
                guard let group = SwiftPlots([modifier.arguments["by"]]) else { return mark }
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
                if let series = SwiftPlots([modifier.arguments["by"]]) { return series.accept(LineStyleBy(mark: mark)) }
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
                if let series = SwiftPlots([modifier.arguments["by"]]) { return series.accept(SymbolBy(mark: mark)) }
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
                if let series = SwiftPlots([modifier.arguments["by"]]) { return series.accept(SymbolSizeBy(mark: mark)) }
                return AnyChartContent(erasing: mark.symbolSize(ChartValues.number(modifier.arguments["size"]) ?? 30))
            },
        ]
    }

    /// A chart of its marks as written drawn by Swift Charts (`ChartTables.swiftCharts`), where a lab asks for it
    /// (`chartEngine` false): its modifiers Swift Charts' own on the view holding it, what they hand down read here.
    struct SwiftChartsChart: View {
        var marks: [ChartNode]
        @Environment(\.chartAxes) private var axes
        @Environment(\.chartDrawsIntoImage) private var drawsIntoImage
        /// Its size, to tell how many categories fit along each axis.
        @State private var size = CGSize.zero
        /// The widest name of a category along x, as the axis writes it.
        @State private var nameWidth = 0.0

        /// Swift Charts' range for a padding, none its own.
        static func plotRange(_ padding: (Double, Double)?) -> PlotDimensionScaleRange {
            .plotDimension(startPadding: padding?.0 ?? 0, endPadding: padding?.1 ?? 0)
        }

        var body: some View {
            let moving = Scrolling(
                axes: axes,
                columns: ChartView.categories(marks, "x"),
                rows: ChartView.categories(marks, "y"),
                size: size,
                column: max(ChartView.band, nameWidth + 8)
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
                    SwiftChartsTables.plottedContent(piece)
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
            ComfortableChart(rows: ChartView.categories(marks, "y")) {
                Group {
                    switch (
                        axes.xDomain.map { ChartView.widened($0, marks, "x", logarithmic: axes.xLog) },
                        axes.yDomain.map { ChartView.widened($0, marks, "y", logarithmic: axes.yLog) }
                    ) {
                    // In one call with the range where there's one: a domain on its own would undo it.
                    case (let x?, let y?):
                        axed.chartXScale(domain: x, range: Self.plotRange(axes.xPadding), type: ChartValues.scaleType(axes.xType))
                            .chartYScale(domain: y, range: Self.plotRange(axes.yPadding), type: ChartValues.scaleType(axes.yType))
                    case (let x?, nil): axed.chartXScale(domain: x, range: Self.plotRange(axes.xPadding), type: ChartValues.scaleType(axes.xType))
                    case (nil, let y?): axed.chartYScale(domain: y, range: Self.plotRange(axes.yPadding), type: ChartValues.scaleType(axes.yType))
                    case (nil, nil): axed
                    }
                }
                .modifier(SwiftChartsScrolling(scrolling: scrolling))
            }
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                size = $0
            }
            .background { measuredNames }
            .preference(
                key: ChartNamesKey.self,
                value: ChartNames(x: ChartView.names(marks, "x"), y: ChartView.names(marks, "y"))
            )
        }

        /// x's names, laid out unseen to measure the widest.
        private var measuredNames: some View {
            VStack {
                ForEach(ChartView.names(marks, "x"), id: \.self) { Text($0).font(.caption2).fixedSize() }
            }
            .fixedSize()
            .hidden()
            .onGeometryChange(for: Double.self) {
                $0.size.width
            } action: {
                nameWidth = $0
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

        private func axis(_ nodes: [ChartNode], _ arguments: [String]) -> AnyAxisContent {
            SwiftChartsAxis.content(nodes, kind: ChartAxis.Kind(marks: marks, arguments: arguments))
        }
    }

    /// Swift Charts' modifiers for how a chart scrolls (`Scrolling`).
    struct SwiftChartsScrolling: ViewModifier {
        var scrolling: Scrolling

        func body(content: Content) -> some View {
            content
                .chartScrollableAxes(scrolling.scroll)
                .modifier(VisibleLength(x: scrolling.xLength, y: scrolling.yLength))
                .modifier(ScrollStart(x: scrolling.axes.xStart, y: scrolling.axes.yStart))
                .modifier(ScrollPosition(x: scrolling.axes.xPosition, y: scrolling.axes.yPosition))
                .modifier(ScrollTargeted(target: scrolling.axes.scrollTarget))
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

    extension SwiftChartsTables {
        /// A mark with its modifiers; nothing when its values don't plot.
        @MainActor static func chartContent(_ node: ChartNode) -> AnyChartContent {
            guard let mark = SwiftChartsTables.marks[node.component]?(node) else { return AnyChartContent(erasing: ChartNothing.content) }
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
                return PointLabels.places(node, modifier) ? mark : SwiftChartsTables.markModifiers[modifier.name]?(mark, modifier) ?? mark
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
            guard let x = SwiftPlots(xs), let y = SwiftPlots(ys) else { return nil }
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
#endif
