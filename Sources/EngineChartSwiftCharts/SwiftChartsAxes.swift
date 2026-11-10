#if canImport(Charts) && !NO_SWIFT_CHARTS
    import ChartEngine
    import Charts
    import EngineChartCore
    import SwiftUI

    /// The view modifiers that configure a Chart in Swift Charts: its own scales, axes, legend and selection, on the
    /// view holding it, after what each does for the engine (`ChartTables.chartViewModifiers`).
    extension SwiftChartsTables {
        private static func xScale(_ view: AnyView, _ modifier: ChartModifier) -> AnyView {
            // A type given alone or with a domain, in the one call: another
            // call without one would undo it.
            let type = ChartValues.scaleType(modifier.arguments["type"])
            switch ChartDomain(modifier.arguments["domain"]) {
            // Numbers go to the chart, which widens them to its marks (`SwiftChartsChart`).
            case .numbers: return view
            case .dates(let range): return AnyView(view.chartXScale(domain: range, type: type))
            case .categories(let names): return AnyView(view.chartXScale(domain: names, type: type))
            // The chart draws a log axis of its own (`SwiftChartsChart.logAxis`).
            case .automatic(let includesZero): return AnyView(view.chartXScale(domain: .automatic(includesZero: includesZero), type: type))
            case nil:
                guard let type else { return view }
                return AnyView(view.chartXScale(type: type))
            }
        }

        private static func yScale(_ view: AnyView, _ modifier: ChartModifier) -> AnyView {
            let type = ChartValues.scaleType(modifier.arguments["type"])
            switch ChartDomain(modifier.arguments["domain"]) {
            case .numbers: return view
            case .dates(let range): return AnyView(view.chartYScale(domain: range, type: type))
            case .categories(let names): return AnyView(view.chartYScale(domain: names, type: type))
            case .automatic(let includesZero): return AnyView(view.chartYScale(domain: .automatic(includesZero: includesZero), type: type))
            case nil:
                guard let type else { return view }
                return AnyView(view.chartYScale(type: type))
            }
        }

        /// `range: .plotDimension(startPadding:endPadding:)`: room left at the plot's ends.
        private static func padded(_ view: AnyView, _ modifier: ChartModifier, x: Bool) -> AnyView {
            guard let (start, end) = ChartValues.plotPadding(modifier.arguments["range"]) else { return view }
            let range: PlotDimensionScaleRange = .plotDimension(startPadding: start, endPadding: end)
            return x ? AnyView(view.chartXScale(range: range)) : AnyView(view.chartYScale(range: range))
        }

        static let chartAxisModifiers: [String: ChartTables.Modifier] = [
            "chartXScale": { view, modifier in padded(xScale(view, modifier), modifier, x: true) },
            "chartYScale": { view, modifier in padded(yScale(view, modifier), modifier, x: false) },
            // The axis's marks the chart builds itself, knowing what it plots (`SwiftChartsChart`).
            "chartXAxis": { view, modifier in
                guard modifier.content["content"] == nil else { return view }
                return AnyView(view.chartXAxis(ChartValues.visibility(modifier.arguments["visibility"])))
            },
            "chartYAxis": { view, modifier in
                guard modifier.content["content"] == nil else { return view }
                return AnyView(view.chartYAxis(ChartValues.visibility(modifier.arguments["visibility"])))
            },
            "chartOverlay": { view, modifier in
                AnyView(SwiftChartsLayered(view: view, layer: ChartLayer(modifier, place: .over)))
            },
            "chartBackground": { view, modifier in
                AnyView(SwiftChartsLayered(view: view, layer: ChartLayer(modifier, place: .behind)))
            },
            // A range goes to the chart, which knows whether its x axis holds dates (`ChartRangeSelection`).
            "chartXSelection": { view, modifier in
                guard modifier.arguments["range"] == nil else { return view }
                return AnyView(ChartSelection(content: view, binding: modifier.arguments["value"], axis: .x))
            },
            "chartYSelection": { view, modifier in
                guard modifier.arguments["range"] == nil else { return view }
                return AnyView(ChartSelection(content: view, binding: modifier.arguments["value"], axis: .y))
            },
            "chartAngleSelection": { view, modifier in
                AnyView(ChartSelection(content: view, binding: modifier.arguments["value"], axis: .angle))
            },
            "chartLegend": { view, modifier in
                // Views in place of the entries.
                if let views = modifier.views["content"] {
                    return AnyView(
                        view.chartLegend(
                            position: ChartValues.annotationPosition(modifier.arguments["position"]),
                            alignment: ChartValues.alignment(modifier.arguments["alignment"]),
                            spacing: ChartValues.number(modifier.arguments["spacing"])
                        ) { HeldViews(views: views) }
                    )
                }
                return AnyView(
                    view.chartLegend(ChartValues.visibility(modifier.arguments["visibility"]))
                        .chartLegend(
                            position: ChartValues.annotationPosition(modifier.arguments["position"]),
                            alignment: ChartValues.alignment(modifier.arguments["alignment"]),
                            spacing: ChartValues.number(modifier.arguments["spacing"])
                        )
                )
            },
            "chartForegroundStyleScale": { view, modifier in
                let (names, written) = ChartTables.scalePairs(modifier)
                let colors = written.compactMap(ChartValues.color)
                if modifier.layoutContent["mapping"] != nil {
                    return ChartTables.mapped(view, modifier) { view, run in
                        let color = { (name: String) -> Color in ChartValues.color(run(name)) ?? .gray }
                        return modifier.arguments["domain"] == nil
                            ? AnyView(view.chartForegroundStyleScale(mapping: color))
                            : AnyView(view.chartForegroundStyleScale(domain: names, mapping: color))
                    }
                }
                let type = ChartValues.scaleType(modifier.arguments["type"])
                // The colors alone, the series taking them in turn.
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    // A type alone, by its being written: a type's value doesn't change what's drawn around the chart.
                    if modifier.arguments.keys.contains("type"), modifier.arguments["range"] == nil {
                        return AnyView(view.chartForegroundStyleScale(type: type))
                    }
                    return AnyView(view.chartForegroundStyleScale(range: colors, type: type))
                }
                // The values alone, Swift Charts' colors in turn by their order.
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(view.chartForegroundStyleScale(domain: names, type: type))
                }
                let count = min(names.count, colors.count)
                return AnyView(
                    view.chartForegroundStyleScale(domain: Array(names.prefix(count)), range: Array(colors.prefix(count)), type: type)
                )
            },
            "chartSymbolScale": { view, modifier in
                let (names, written) = ChartTables.scalePairs(modifier)
                let shapes: [BasicChartSymbolShape] = written.compactMap { ChartValues.chartSymbol($0) }
                if modifier.layoutContent["mapping"] != nil {
                    return ChartTables.mapped(view, modifier) { view, run in
                        let shape = { (name: String) -> BasicChartSymbolShape in ChartValues.chartSymbol(run(name)) ?? .circle }
                        return modifier.arguments["domain"] == nil
                            ? AnyView(view.chartSymbolScale(mapping: shape))
                            : AnyView(view.chartSymbolScale(domain: names, mapping: shape))
                    }
                }
                // The shapes alone, values taking them in turn; the values alone, Swift Charts' shapes by their order.
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(view.chartSymbolScale(range: shapes))
                }
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(view.chartSymbolScale(domain: names))
                }
                let pairs = Array(zip(names, shapes))
                let mapped = Dictionary(pairs) { first, _ in first }
                return AnyView(view.chartSymbolScale(domain: pairs.map(\.0)) { (name: String) in mapped[name] ?? .circle })
            },
            "chartLineStyleScale": { view, modifier in
                let (names, written) = ChartTables.scalePairs(modifier)
                let styles = written.compactMap { ChartValues.strokeStyle($0) }
                if modifier.layoutContent["mapping"] != nil {
                    return ChartTables.mapped(view, modifier) { view, run in
                        let stroke = { (name: String) -> StrokeStyle in ChartValues.strokeStyle(run(name)) ?? StrokeStyle(lineWidth: 2) }
                        return modifier.arguments["domain"] == nil
                            ? AnyView(view.chartLineStyleScale(mapping: stroke))
                            : AnyView(view.chartLineStyleScale(domain: names, mapping: stroke))
                    }
                }
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(view.chartLineStyleScale(range: styles))
                }
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(view.chartLineStyleScale(domain: names))
                }
                let pairs = Array(zip(names, styles))
                let mapped = Dictionary(pairs) { first, _ in first }
                return AnyView(
                    view.chartLineStyleScale(domain: pairs.map(\.0)) { (name: String) in mapped[name] ?? StrokeStyle(lineWidth: 2) }
                )
            },
            "chartSymbolSizeScale": { view, modifier in
                let (names, written) = ChartTables.scalePairs(modifier)
                let sizes = written.compactMap { ChartValues.number($0).map(Double.init) }
                if modifier.layoutContent["mapping"] != nil {
                    return ChartTables.mapped(view, modifier) { view, run in
                        let size = { (name: String) -> CGFloat in ChartValues.number(run(name)) ?? 30 }
                        return modifier.arguments["domain"] == nil
                            ? AnyView(view.chartSymbolSizeScale(mapping: size))
                            : AnyView(view.chartSymbolSizeScale(domain: names, mapping: size))
                    }
                }
                let type = ChartValues.scaleType(modifier.arguments["type"])
                if modifier.arguments.keys.contains("type"), modifier.arguments["domain"] == nil,
                    modifier.arguments["range"] == nil
                {
                    return AnyView(view.chartSymbolSizeScale(type: type))
                }
                // Numbers, or none given: sizes from the range's low to its high.
                if case .numbers(let domain)? = ChartDomain(modifier.arguments["domain"]), let low = sizes.min(),
                    let high = sizes.max()
                {
                    return AnyView(view.chartSymbolSizeScale(domain: domain, range: CGFloat(low)...CGFloat(high)))
                }
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil, let low = sizes.min(),
                    let high = sizes.max()
                {
                    return AnyView(view.chartSymbolSizeScale(range: low...high))
                }
                // The names alone, sizes by their order: none for the first up to the largest for the last, as names
                // are sized with no scale. Swift Charts traps on names with no range (iOS 27 and macOS 27, measured).
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    let share = { (name: String) -> CGFloat in
                        names.count > 1 ? CGFloat(names.firstIndex(of: name) ?? 0) / CGFloat(names.count - 1) : 1
                    }
                    return AnyView(view.chartSymbolSizeScale(domain: names) { (name: String) in ChartTables.largestSymbol * share(name) })
                }
                let pairs = Array(zip(names, sizes))
                let mapped = Dictionary(pairs) { first, _ in first }
                return AnyView(view.chartSymbolSizeScale(domain: pairs.map(\.0)) { (name: String) in CGFloat(mapped[name] ?? 30) })
            },
            "chartXAxisLabel": { view, modifier in
                // Views for the title: Swift Charts' own, the engine's in the title's place.
                if let views = modifier.views["content"] {
                    return AnyView(
                        view.chartXAxisLabel(
                            position: ChartValues.annotationPosition(modifier.arguments["position"]),
                            alignment: ChartValues.alignment(modifier.arguments["alignment"]) ?? .center,
                            spacing: ChartValues.number(modifier.arguments["spacing"])
                        ) { HeldViews(views: views) }
                    )
                }
                return AnyView(
                    view.chartXAxisLabel(
                        ChartValues.string(modifier.arguments["label"]) ?? "",
                        position: ChartValues.annotationPosition(modifier.arguments["position"]),
                        alignment: ChartValues.alignment(modifier.arguments["alignment"]) ?? .center,
                        spacing: ChartValues.number(modifier.arguments["spacing"])
                    )
                )
            },
            "chartYAxisLabel": { view, modifier in
                if let views = modifier.views["content"] {
                    return AnyView(
                        view.chartYAxisLabel(
                            position: ChartValues.annotationPosition(modifier.arguments["position"]),
                            alignment: ChartValues.alignment(modifier.arguments["alignment"]) ?? .center,
                            spacing: ChartValues.number(modifier.arguments["spacing"])
                        ) { HeldViews(views: views) }
                    )
                }
                return AnyView(
                    view.chartYAxisLabel(
                        ChartValues.string(modifier.arguments["label"]) ?? "",
                        position: ChartValues.annotationPosition(modifier.arguments["position"]),
                        alignment: ChartValues.alignment(modifier.arguments["alignment"]) ?? .center,
                        spacing: ChartValues.number(modifier.arguments["spacing"])
                    )
                )
            },
        ]
    }

    /// `.chartXSelection(value: $picked)`: dates unless the property holds
    /// numbers, as its declaration says.
    /// `chartXSelection(value:)`, `chartYSelection(value:)`, `chartAngleSelection(value:)` on Swift Charts: the
    /// binding as the state it's bound to holds it, a number, a name or a date.
    struct ChartSelection: View {
        enum Axis { case x, y, angle }
        var content: AnyView
        var binding: ChartValue?
        var axis: Axis

        var body: some View {
            let value = ChartValues.binding(binding) ?? .constant(.null)
            let kind = ChartValues.bindingKind(binding)
            switch kind {
            case "number":
                select(Binding<Double?>(get: { value.wrappedValue.number }, set: { value.wrappedValue = $0.map(ChartValue.number) ?? .null }))
            case "string":
                select(
                    Binding<String?>(
                        get: { if case .string(let text) = value.wrappedValue { text } else { nil } },
                        set: { value.wrappedValue = $0.map(ChartValue.string) ?? .null }
                    )
                )
            default:
                select(
                    Binding<Date?>(
                        get: { ChartValues.date(value.wrappedValue) }, set: { value.wrappedValue = $0.map { ChartValues.moment($0) } ?? .null }
                    )
                )
            }
        }

        @ViewBuilder private func select<P: Plottable>(_ selected: Binding<P?>) -> some View {
            switch axis {
            case .x: content.chartXSelection(value: selected)
            case .y: content.chartYSelection(value: selected)
            case .angle: content.chartAngleSelection(value: selected)
            }
        }
    }

    /// An axis's marks in Swift Charts, built where the chart knows what the axis plots.
    enum SwiftChartsAxis {
        static var collisions: AxisValueLabelCollisionResolution { .greedy(minimumSpacing: 4) }

        static func content(_ nodes: [ChartNode], kind: ChartAxis.Kind?) -> AnyAxisContent {
            let parts = nodes.filter { $0.component == "AxisMarks" }.map { axisMarks($0, kind: kind) }
            guard let first = parts.first else { return AnyAxisContent(erasing: AxisMarks(values: [Double]())) }
            return parts.dropFirst().reduce(first) { AnyAxisContent(erasing: pair($0, $1)) }
        }

        @AxisContentBuilder private static func pair(_ a: AnyAxisContent, _ b: AnyAxisContent) -> some AxisContent {
            a
            b
        }

        @AxisMarkBuilder private static func pair(_ a: AnyAxisMark, _ b: AnyAxisMark) -> some AxisMark {
            a
            b
        }

        /// `asked`: the axis's values are written, so each label is one asked for.
        private static func combined(_ nodes: [ChartNode], asked: Bool = false) -> AnyAxisMark? {
            let marks = nodes.compactMap { mark($0, asked: asked) }
            return marks.first.map { first in marks.dropFirst().reduce(first) { AnyAxisMark(pair($0, $1)) } }
        }

        /// `AxisMarks { value in … }` evaluates its marks for each value;
        /// `AxisMarks { … }` once for all.
        private static func axisMarks(_ node: ChartNode, kind: ChartAxis.Kind?) -> AnyAxisContent {
            let preset = ChartValues.axisPreset(node.arguments["preset"])
            let position = ChartValues.axisPosition(node.arguments["position"])
            let build: ((AxisValue) -> AnyAxisMark)?
            // Values written out, each a label asked for: none left out.
            let asked: Bool = if case .array? = node.arguments["values"] { true } else { false }
            if let perValue = node.layoutContent["content"] {
                build = { value in
                    combined(
                        perValue.marks(
                            ChartAxisValue(value: axisValue(value, kind: kind), index: value.index, count: value.count)
                        ),
                        asked: asked
                    )
                        ?? AnyAxisMark(AxisValueLabel { EmptyView() })
                }
            } else if let marks = combined(node.content["content"] ?? [], asked: asked) {
                build = { _ in marks }
            } else {
                build = nil
            }
            // Swift Charts' own marks, their labels in the format the card gave.
            if let format = ChartValues.dateFormat(node.arguments["format"]) {
                if case .array(let items)? = node.arguments["values"] {
                    let dates = items.compactMap { if case .date(let date)? = Plots.datum($0) { date } else { nil } }
                    return AnyAxisContent(erasing: AxisMarks(format: format, preset: preset, position: position, values: dates))
                }
                return AnyAxisContent(
                    erasing: AxisMarks(
                        format: format, preset: preset, position: position, values: ChartValues.axisMarkValues(node.arguments["values"]) ?? .automatic
                    )
                )
            }
            if let values = ChartValues.axisMarkValues(node.arguments["values"]) {
                guard let build else {
                    return AnyAxisContent(erasing: AxisMarks(preset: preset, position: position, values: values))
                }
                return AnyAxisContent(
                    erasing: AxisMarks(preset: preset, position: position, values: values, content: build)
                )
            }
            guard case .array(let items)? = node.arguments["values"] else {
                guard let build else { return AnyAxisContent(erasing: AxisMarks(preset: preset, position: position)) }
                return AnyAxisContent(erasing: AxisMarks(preset: preset, position: position, content: build))
            }
            let data = items.compactMap { Plots.datum($0) }
            let numbers = data.compactMap { if case .number(let n) = $0 { n } else { nil } }
            let dates = data.compactMap { if case .date(let d) = $0 { d } else { nil } }
            let texts = data.compactMap { if case .text(let t) = $0 { t } else { nil } }
            if numbers.count == data.count { return axisMarks(preset, position, numbers, build) }
            if dates.count == data.count { return axisMarks(preset, position, dates, build) }
            return axisMarks(preset, position, texts, build)
        }

        private static func axisMarks<V: Plottable>(
            _ preset: AxisMarkPreset,
            _ position: AxisMarkPosition,
            _ values: [V],
            _ build: ((AxisValue) -> AnyAxisMark)?
        ) -> AnyAxisContent {
            guard let build else {
                return AnyAxisContent(erasing: AxisMarks(preset: preset, position: position, values: values))
            }
            return AnyAxisContent(
                erasing: AxisMarks(preset: preset, position: position, values: values, content: build)
            )
        }

        /// The value a mark is for, as the card sees it. Swift Charts reads
        /// any value as any type (a number as a date after 2001), so the
        /// axis's kind decides; without marks, a date first.
        private static func axisValue(_ value: AxisValue, kind: ChartAxis.Kind?) -> ChartValue {
            switch kind {
            case .numbers?: return value.as(Double.self).map(ChartValue.number) ?? .null
            case .dates?: return value.as(Date.self).map { ChartValues.moment($0) } ?? .null
            case .categories?: return value.as(String.self).map(ChartValue.string) ?? .null
            case nil: break
            }
            if let date = value.as(Date.self) { return ChartValues.moment(date) }
            if let number = value.as(Double.self) { return .number(number) }
            if let text = value.as(String.self) { return .string(text) }
            return .null
        }

        private static func mark(_ node: ChartNode, asked: Bool = false) -> AnyAxisMark? {
            var mark: AnyAxisMark
            // Labels that would run into each other skip, as a designer
            // leaves out every other one rather than overlap them; those at
            // values the card wrote out are each asked for, and stay, as
            // SwiftUI keeps them: greedy left out the last, at the plot's end.
            let collisions =
                ChartValues.collisionResolution(node.arguments["collisionResolution"])
                ?? (asked ? AxisValueLabelCollisionResolution.automatic : Self.collisions)
            let orientation = ChartValues.labelOrientation(node.arguments["orientation"])
            let arguments = node.arguments
            let centered = arguments["centered"].map(\.isTruthy)
            let stroke = ChartValues.strokeStyle(arguments["stroke"])
            switch node.component {
            case "AxisGridLine": mark = AnyAxisMark(AxisGridLine(centered: centered, stroke: stroke))
            case "AxisTick":
                if let points = ChartValues.number(arguments["length"]) {
                    mark = AnyAxisMark(AxisTick(centered: centered, length: points, stroke: stroke))
                } else {
                    mark = AnyAxisMark(
                        AxisTick(centered: centered, length: tickLength(arguments["length"]), stroke: stroke)
                    )
                }
            case "AxisValueLabel":
                let anchor = ChartValues.unitPoint(arguments["anchor"])
                let horizontal = ChartValues.number(arguments["horizontalSpacing"])
                let vertical = ChartValues.number(arguments["verticalSpacing"])
                if node.content["content"] != nil {
                    let views = node.views["content"]
                    mark = AnyAxisMark(
                        AxisValueLabel(
                            centered: centered,
                            anchor: anchor,
                            collisionResolution: collisions,
                            orientation: orientation,
                            horizontalSpacing: horizontal,
                            verticalSpacing: vertical
                        ) { HeldViews(views: views) }
                    )
                } else if let label = ChartValues.string(arguments["label"]) {
                    mark = AnyAxisMark(
                        AxisValueLabel(
                            label,
                            centered: centered,
                            anchor: anchor,
                            collisionResolution: collisions,
                            orientation: orientation,
                            horizontalSpacing: horizontal,
                            verticalSpacing: vertical
                        )
                    )
                } else if let format = ChartValues.dateFormat(arguments["format"]) {
                    mark = AnyAxisMark(
                        AxisValueLabel(
                            format: format,
                            centered: centered,
                            anchor: anchor,
                            collisionResolution: collisions,
                            orientation: orientation,
                            horizontalSpacing: horizontal,
                            verticalSpacing: vertical
                        )
                    )
                } else {
                    mark = AnyAxisMark(
                        AxisValueLabel(
                            centered: centered,
                            anchor: anchor,
                            collisionResolution: collisions,
                            orientation: orientation,
                            horizontalSpacing: horizontal,
                            verticalSpacing: vertical
                        )
                    )
                }
            default: return nil
            }
            for modifier in node.modifiers {
                switch modifier.name {
                case "font": mark = AnyAxisMark(mark.font(ChartValues.font(modifier.arguments["font"])))
                case "foregroundStyle":
                    if let style = ChartValues.shapeStyle(modifier.arguments["style"]) {
                        mark = AnyAxisMark(mark.foregroundStyle(style))
                    }
                default: break
                }
            }
            return mark
        }

        /// `.label`, `.longestLabel`, `.automatic`.
        private static func tickLength(_ value: ChartValue?) -> AxisTick.Length {
            guard case .symbol(let symbol)? = value else { return .automatic }
            switch symbol.name {
            case "label": return .label
            case "longestLabel": return .longestLabel
            default: return .automatic
            }
        }
    }

    extension ChartScrollTarget {
        private var limitBehavior: ValueAlignedLimitBehavior {
            switch limit {
            case "always": .always
            case "never": .never
            default: .automatic
            }
        }

        /// Swift Charts' own.
        var behavior: ValueAlignedChartScrollTargetBehavior {
            switch (step, major) {
            case (.unit(let unit), .unit(let major)?):
                .valueAligned(unit: unit, majorAlignment: .unit(major), limitBehavior: limitBehavior)
            case (.unit(let unit), _):
                .valueAligned(unit: unit, majorAlignment: page ? .page : nil, limitBehavior: limitBehavior)
            case (.matching(let parts), .matching(let major)?):
                .valueAligned(matching: parts, majorAlignment: .matching(major), limitBehavior: limitBehavior)
            case (.matching(let parts), _):
                .valueAligned(matching: parts, majorAlignment: page ? .page : nil, limitBehavior: limitBehavior)
            }
        }
    }

    /// A chart with a layer: Swift Charts' modifier with its proxy, where Swift Charts draws the chart; the engine's
    /// is handed down (`ChartLayered.handedDown`).
    struct SwiftChartsLayered: View {
        var view: AnyView
        var layer: ChartLayer
        @Environment(\.chartEngine) private var engine
        /// The chart's names along each axis, as it says them (`ChartNamesKey`): Swift Charts' proxy traps on
        /// `xDomain(dataType: String.self)` along an axis of numbers (iOS 27, measured).
        @State private var names = ChartNames()

        var body: some View {
            if engine {
                view
            } else {
                layered.onPreferenceChange(ChartNamesKey.self) { names = $0 }
            }
        }

        @ViewBuilder private var layered: some View {
            let names = (names.x, names.y)
            switch layer.place {
            case .over: view.chartOverlay(alignment: layer.alignment) { proxy in Self.whole(layer, proxy, names) }
            case .behind: view.chartBackground(alignment: layer.alignment) { proxy in Self.whole(layer, proxy, names) }
            case .plot:
                // A clear plot-sized view with the gesture (Lowering+ChartInteraction), over the plot: its
                // locations are the plot's, as `proxy.value(atX:)` reads them.
                view.chartOverlay(alignment: .topLeading) { proxy in
                    GeometryReader { geometry in
                        let plot = proxy.plotFrame.map { geometry[$0] } ?? CGRect(origin: .zero, size: geometry.size)
                        ChartOverlayView(
                            content: layer.content,
                            proxy: ChartOverlayView.value(proxy, plot: plot, names: names)
                        )
                        .frame(width: plot.width, height: plot.height)
                        .offset(x: plot.minX, y: plot.minY)
                    }
                }
            }
        }

        /// Over or behind the whole chart, as SwiftUI lays it; the plot's frame in it for `proxy.plotFrame`.
        private static func whole(_ layer: ChartLayer, _ proxy: ChartProxy, _ names: ([String], [String])) -> some View
        {
            GeometryReader { geometry in
                let plot = proxy.plotFrame.map { geometry[$0] }
                ChartOverlayView(content: layer.content, proxy: ChartOverlayView.value(proxy, plot: plot, names: names))
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: layer.alignment)
            }
        }
    }

    /// A chart's names along x and up y, as it plots them, for what's over it to read (`proxy.xDomain(dataType:)`).
    struct ChartNames: Equatable {
        var x: [String] = []
        var y: [String] = []
    }

    struct ChartNamesKey: PreferenceKey {
        static let defaultValue = ChartNames()
        static func reduce(value: inout ChartNames, nextValue: () -> ChartNames) {
            let next = nextValue()
            if next != ChartNames() { value = next }
        }
    }

    extension ChartOverlayView {
        /// Swift Charts' proxy as data, the plot's frame where the content is.
        static func value(_ proxy: ChartProxy, plot: CGRect?, names: ([String], [String])) -> ChartValue {
            let size = proxy.plotSize
            return value(
                size: size,
                frame: plot ?? CGRect(origin: .zero, size: size),
                names: names,
                x: ends(
                    numbers: (proxy.value(atX: 0, as: Double.self), proxy.value(atX: size.width, as: Double.self)),
                    dates: (proxy.value(atX: 0, as: Date.self), proxy.value(atX: size.width, as: Date.self))
                ),
                y: ends(
                    numbers: (proxy.value(atY: 0, as: Double.self), proxy.value(atY: size.height, as: Double.self)),
                    dates: (proxy.value(atY: 0, as: Date.self), proxy.value(atY: size.height, as: Date.self))
                )
            )
        }

    }
#endif
