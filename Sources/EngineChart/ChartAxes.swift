#if canImport(Charts)
    import ChartEngine
    import Charts
    import SwiftUI

    /// The view modifiers that configure a Chart: scales and axes.
    extension ChartTables {
        /// A scale's domain as the names its values read as, the way marks name them.
        static func scaleNames(_ value: ChartValue?) -> [String] {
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
        static let largestSymbol: CGFloat = 1181

        /// A scale's values and what each is drawn with, as written: `domain:` and `range:`, or pairs held in a value
        /// (`(colorsByName)`), by their keys in order. What's drawn is empty for the values alone.
        static func scalePairs(_ modifier: ChartModifier) -> (names: [String], drawn: [ChartValue]) {
            if case .object(let pairs)? = modifier.arguments["pairs"] {
                let keys = pairs.keys.sorted()
                return (keys, keys.compactMap { pairs[$0] })
            }
            let drawn: [ChartValue] = if case .array(let items)? = modifier.arguments["range"] { items } else { [] }
            return (scaleNames(modifier.arguments["domain"]), drawn)
        }

        /// A scale by the card's mapping (`chartSymbolScale { name in … }`): its closure run, for a value where the
        /// chart asks.
        @MainActor static func mapped(
            _ view: AnyView,
            _ modifier: ChartModifier,
            _ scale: @escaping @MainActor (AnyView, @escaping (String) -> ChartValue) -> AnyView
        ) -> AnyView {
            AnyView(view.modifier(ScaleMapping(mapping: modifier.functions["mapping"], scale: scale)))
        }

        public static let chartViewModifiers: [String: Modifier] = chartInteractionModifiers.merging(chartAxisModifiers) { first, _ in first }

        /// `chartXAxisLabel("Day", position: .bottom)`'s title.
        private static func title(_ modifier: ChartModifier) -> ChartAxes.Title {
            ChartAxes.Title(
                text: ChartValues.string(modifier.arguments["label"]) ?? "", position: ChartValues.positionName(modifier.arguments["position"]),
                alignment: ChartValues.alignment(modifier.arguments["alignment"]),
                spacing: ChartValues.number(modifier.arguments["spacing"]).map(Double.init),
                content: modifier.views["content"]
            )
        }

        private static func xScale(_ view: AnyView, _ modifier: ChartModifier) -> AnyView {
            // A type given alone or with a domain, in the one call: another
            // call without one would undo it.
            let type = ChartValues.scaleType(modifier.arguments["type"])
            switch ChartDomain(modifier.arguments["domain"]) {
            // Numbers go to the chart, which widens them to its marks.
            case .numbers(let range):
                return AnyView(
                    view.transformEnvironment(\.chartAxes) {
                        $0.xDomain = range
                        $0.xType = type
                        $0.xLog = ChartValues.isLog(modifier.arguments["type"])
                        $0.xWarp = ChartValues.scaleWarp(modifier.arguments["type"])
                    }
                )
            case .dates(let range):
                return AnyView(
                    view.chartXScale(domain: range, type: type).transformEnvironment(\.chartAxes) {
                        $0.xDates = range
                    }
                )
            case .categories(let names): return AnyView(view.chartXScale(domain: names, type: type))
            // The chart draws a log axis of its own (`ChartView.logAxis`).
            case .automatic(let includesZero):
                return AnyView(
                    view.chartXScale(domain: .automatic(includesZero: includesZero), type: type)
                        .transformEnvironment(\.chartAxes) {
                            $0.xIncludesZero = includesZero
                            $0.xLog = ChartValues.isLog(modifier.arguments["type"])
                            $0.xWarp = ChartValues.scaleWarp(modifier.arguments["type"])
                        }
                )
            case nil:
                guard let type else { return view }
                return AnyView(
                    view.chartXScale(type: type)
                        .transformEnvironment(\.chartAxes) {
                            $0.xLog = ChartValues.isLog(modifier.arguments["type"])
                            $0.xWarp = ChartValues.scaleWarp(modifier.arguments["type"])
                        }
                )
            }
        }

        private static func yScale(_ view: AnyView, _ modifier: ChartModifier) -> AnyView {
            // A type given alone or with a domain, in the one call: another
            // call without one would undo it.
            let type = ChartValues.scaleType(modifier.arguments["type"])
            switch ChartDomain(modifier.arguments["domain"]) {
            // Numbers go to the chart, which widens them to its marks.
            case .numbers(let range):
                return AnyView(
                    view.transformEnvironment(\.chartAxes) {
                        $0.yDomain = range
                        $0.yType = type
                        $0.yLog = ChartValues.isLog(modifier.arguments["type"])
                        $0.yWarp = ChartValues.scaleWarp(modifier.arguments["type"])
                    }
                )
            case .dates(let range): return AnyView(view.chartYScale(domain: range, type: type))
            case .categories(let names): return AnyView(view.chartYScale(domain: names, type: type))
            // The chart draws a log axis of its own (`ChartView.logAxis`).
            case .automatic(let includesZero):
                return AnyView(
                    view.chartYScale(domain: .automatic(includesZero: includesZero), type: type)
                        .transformEnvironment(\.chartAxes) {
                            $0.yIncludesZero = includesZero
                            $0.yLog = ChartValues.isLog(modifier.arguments["type"])
                            $0.yWarp = ChartValues.scaleWarp(modifier.arguments["type"])
                        }
                )
            case nil:
                guard let type else { return view }
                return AnyView(
                    view.chartYScale(type: type)
                        .transformEnvironment(\.chartAxes) {
                            $0.yLog = ChartValues.isLog(modifier.arguments["type"])
                            $0.yWarp = ChartValues.scaleWarp(modifier.arguments["type"])
                        }
                )
            }
        }

        /// `range: .plotDimension(startPadding:endPadding:)`: room left at the plot's ends, Swift Charts' and
        /// the engine's.
        private static func padded(_ view: AnyView, _ modifier: ChartModifier, x: Bool) -> AnyView {
            guard let (start, end) = ChartValues.plotPadding(modifier.arguments["range"]) else { return view }
            let range: PlotDimensionScaleRange = .plotDimension(startPadding: start, endPadding: end)
            return AnyView(
                (x ? AnyView(view.chartXScale(range: range)) : AnyView(view.chartYScale(range: range)))
                    .transformEnvironment(\.chartAxes) { axes in
                        if x { axes.xPadding = (start, end) } else { axes.yPadding = (start, end) }
                    }
            )
        }

        private static let chartAxisModifiers: [String: Modifier] = [
            "chartXScale": { view, modifier in ChartTables.padded(ChartTables.xScale(view, modifier), modifier, x: true) },
            "chartYScale": { view, modifier in ChartTables.padded(ChartTables.yScale(view, modifier), modifier, x: false) },
            "chartXAxis": { view, modifier in
                guard let nodes = modifier.content["content"] else {
                    let visibility = ChartValues.visibility(modifier.arguments["visibility"])
                    return AnyView(view.chartXAxis(visibility).transformEnvironment(\.chartAxes) { $0.xHidden = visibility == .hidden })
                }
                return AnyView(view.transformEnvironment(\.chartAxes) { $0.x = nodes })
            },
            "chartYAxis": { view, modifier in
                guard let nodes = modifier.content["content"] else {
                    let visibility = ChartValues.visibility(modifier.arguments["visibility"])
                    return AnyView(view.chartYAxis(visibility).transformEnvironment(\.chartAxes) { $0.yHidden = visibility == .hidden })
                }
                return AnyView(view.transformEnvironment(\.chartAxes) { $0.y = nodes })
            },
            "chartOverlay": { view, modifier in
                AnyView(ChartLayered(view: view, layer: ChartLayer(modifier, place: .over)))
            },
            "chartBackground": { view, modifier in
                AnyView(ChartLayered(view: view, layer: ChartLayer(modifier, place: .behind)))
            },
            "chartXSelection": { view, modifier in
                // A range goes to the chart, which knows whether its x axis holds dates.
                if let range = modifier.arguments["range"] {
                    return AnyView(view.environment(\.chartRangeSelection, range))
                }
                // The engine reads it from the axes; Swift Charts from its modifier.
                let value = modifier.arguments["value"]
                return AnyView(
                    ChartSelection(
                        content: AnyView(view.transformEnvironment(\.chartAxes) { $0.xSelection = value }), binding: value, axis: .x
                    )
                )
            },
            "chartYSelection": { view, modifier in
                // A range up y, as `range:` along x.
                if let range = modifier.arguments["range"] {
                    return AnyView(view.environment(\.chartYRangeSelection, range))
                }
                let value = modifier.arguments["value"]
                return AnyView(
                    ChartSelection(
                        content: AnyView(view.transformEnvironment(\.chartAxes) { $0.ySelection = value }), binding: value, axis: .y
                    )
                )
            },
            "chartAngleSelection": { view, modifier in
                let value = modifier.arguments["value"]
                return AnyView(
                    ChartSelection(
                        content: AnyView(view.transformEnvironment(\.chartAxes) { $0.angleSelection = value }), binding: value,
                        axis: .angle
                    )
                )
            },
            "chartScrollableAxes": { view, modifier in
                let axes = ChartValues.axes(modifier.arguments["axes"]) ?? []
                return AnyView(view.transformEnvironment(\.chartAxes) { $0.scroll = axes })
            },
            "chartXVisibleDomain": { view, modifier in
                let length = ChartValues.number(modifier.arguments["length"]).map(Double.init)
                return AnyView(view.transformEnvironment(\.chartAxes) { $0.xVisible = length })
            },
            "chartYVisibleDomain": { view, modifier in
                let length = ChartValues.number(modifier.arguments["length"]).map(Double.init)
                return AnyView(view.transformEnvironment(\.chartAxes) { $0.yVisible = length })
            },
            "chartScrollPosition": { view, modifier in
                let x = modifier.arguments["initialX"]
                let y = modifier.arguments["initialY"]
                let (xBinding, yBinding) = (modifier.arguments["x"], modifier.arguments["y"])
                return AnyView(
                    view.transformEnvironment(\.chartAxes) { axes in
                        if let x { axes.xStart = x }
                        if let y { axes.yStart = y }
                        if let xBinding { axes.xPosition = xBinding }
                        if let yBinding { axes.yPosition = yBinding }
                    }
                )
            },
            "chartScrollTargetBehavior": { view, modifier in
                let target = ChartScrollTarget(modifier.arguments["behavior"])
                return AnyView(view.transformEnvironment(\.chartAxes) { $0.scrollTarget = target })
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
                        .transformEnvironment(\.chartAxes) { axes in
                            axes.legendContent = views
                            if modifier.arguments["position"] != nil {
                                axes.legendPosition = ChartValues.positionName(modifier.arguments["position"])
                            }
                            axes.legendAlignment = ChartValues.alignment(modifier.arguments["alignment"])
                            if let spacing = ChartValues.number(modifier.arguments["spacing"]) {
                                axes.legendSpacing = Double(spacing)
                            }
                        }
                    )
                }
                return AnyView(
                    view.chartLegend(ChartValues.visibility(modifier.arguments["visibility"]))
                        .chartLegend(
                            position: ChartValues.annotationPosition(modifier.arguments["position"]),
                            alignment: ChartValues.alignment(modifier.arguments["alignment"]),
                            spacing: ChartValues.number(modifier.arguments["spacing"])
                        )
                        .transformEnvironment(\.chartAxes) { axes in
                            if modifier.arguments["visibility"] != nil {
                                axes.legend = ChartValues.visibility(modifier.arguments["visibility"])
                            }
                            if modifier.arguments["position"] != nil {
                                axes.legendPosition = ChartValues.positionName(modifier.arguments["position"])
                            }
                            if let alignment = ChartValues.alignment(modifier.arguments["alignment"]) { axes.legendAlignment = alignment }
                            if let spacing = ChartValues.number(modifier.arguments["spacing"]) { axes.legendSpacing = Double(spacing) }
                        }
                )
            },
            "chartForegroundStyleScale": { view, modifier in
                let (names, written) = scalePairs(modifier)
                let colors = written.compactMap(ChartValues.color)
                if modifier.layoutContent["mapping"] != nil {
                    return mapped(view, modifier) { view, run in
                        let color = { (name: String) -> Color in ChartValues.color(run(name)) ?? .gray }
                        let scaled =
                            modifier.arguments["domain"] == nil
                            ? AnyView(view.chartForegroundStyleScale(mapping: color))
                            : AnyView(view.chartForegroundStyleScale(domain: names, mapping: color))
                        return AnyView(
                            scaled.transformEnvironment(\.chartAxes) { axes in
                                (axes.styleOrder, axes.styleMapping) = (names, { ChartValues.color(run($0)) })
                            }
                        )
                    }
                }
                let type = ChartValues.scaleType(modifier.arguments["type"])
                // The colors alone, the series taking them in turn.
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    // A type alone, by its being written: a type's value doesn't change what's drawn around the chart.
                    if modifier.arguments.keys.contains("type"), modifier.arguments["range"] == nil {
                        return AnyView(view.chartForegroundStyleScale(type: type))
                    }
                    return AnyView(
                        view.chartForegroundStyleScale(range: colors, type: type)
                            .transformEnvironment(\.chartAxes) { $0.styleRange = colors }
                    )
                }
                // The values alone, Swift Charts' colors in turn by their order.
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(
                        view.chartForegroundStyleScale(domain: names, type: type).transformEnvironment(\.chartAxes)
                        { $0.styleOrder = names }
                    )
                }
                let count = min(names.count, colors.count)
                return AnyView(
                    view.chartForegroundStyleScale(
                        domain: Array(names.prefix(count)),
                        range: Array(colors.prefix(count)),
                        type: type
                    )
                    .transformEnvironment(\.chartAxes) { axes in
                        axes.styleOrder = names
                        for (name, color) in zip(names, colors) { axes.styles[name] = color }
                    }
                )
            },
            "chartSymbolScale": { view, modifier in
                let (names, written) = scalePairs(modifier)
                let shapes: [(name: String, shape: BasicChartSymbolShape)] = written.compactMap { item in
                    guard case .symbol(let symbol) = item, let shape = ChartValues.chartSymbol(item) else { return nil }
                    return (symbol.name, shape)
                }
                if modifier.layoutContent["mapping"] != nil {
                    return mapped(view, modifier) { view, run in
                        let shape = { (name: String) -> BasicChartSymbolShape in
                            ChartValues.chartSymbol(run(name)) ?? .circle
                        }
                        let scaled =
                            modifier.arguments["domain"] == nil
                            ? AnyView(view.chartSymbolScale(mapping: shape))
                            : AnyView(view.chartSymbolScale(domain: names, mapping: shape))
                        return AnyView(
                            scaled.transformEnvironment(\.chartAxes) { axes in
                                axes.symbolOrder = names
                                axes.symbolMapping = { name in
                                    if case .symbol(let symbol) = run(name) { symbol.name } else { nil }
                                }
                            }
                        )
                    }
                }
                // The shapes alone, values taking them in turn; the values alone, Swift Charts' shapes by their order.
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(
                        view.chartSymbolScale(range: shapes.map(\.shape)).transformEnvironment(\.chartAxes) {
                            $0.symbolRange = shapes.map(\.name)
                        }
                    )
                }
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(
                        view.chartSymbolScale(domain: names).transformEnvironment(\.chartAxes) {
                            $0.symbolOrder = names
                        }
                    )
                }
                let pairs = Array(zip(names, shapes))
                let mapped = Dictionary(pairs.map { ($0.0, $0.1.shape) }) { first, _ in first }
                return AnyView(
                    view.chartSymbolScale(domain: pairs.map(\.0)) { (name: String) in mapped[name] ?? .circle }
                        .transformEnvironment(\.chartAxes) { axes in
                            axes.symbolOrder = pairs.map(\.0)
                            for (name, shape) in pairs { axes.symbols[name] = shape.name }
                        }
                )
            },
            "chartLineStyleScale": { view, modifier in
                let (names, written) = scalePairs(modifier)
                let styles = written.compactMap { ChartValues.strokeStyle($0) }
                if modifier.layoutContent["mapping"] != nil {
                    return mapped(view, modifier) { view, run in
                        let stroke = { (name: String) -> StrokeStyle in
                            ChartValues.strokeStyle(run(name)) ?? StrokeStyle(lineWidth: 2)
                        }
                        let scaled =
                            modifier.arguments["domain"] == nil
                            ? AnyView(view.chartLineStyleScale(mapping: stroke))
                            : AnyView(view.chartLineStyleScale(domain: names, mapping: stroke))
                        return AnyView(
                            scaled.transformEnvironment(\.chartAxes) { axes in
                                (axes.lineStyleOrder, axes.lineStyleMapping) = (names, { ChartValues.strokeStyle(run($0)) })
                            }
                        )
                    }
                }
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(
                        view.chartLineStyleScale(range: styles).transformEnvironment(\.chartAxes) {
                            $0.lineStyleRange = styles
                        }
                    )
                }
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    return AnyView(
                        view.chartLineStyleScale(domain: names).transformEnvironment(\.chartAxes) {
                            $0.lineStyleOrder = names
                        }
                    )
                }
                let pairs = Array(zip(names, styles))
                let mapped = Dictionary(pairs) { first, _ in first }
                return AnyView(
                    view.chartLineStyleScale(domain: pairs.map(\.0)) { (name: String) in
                        mapped[name] ?? StrokeStyle(lineWidth: 2)
                    }
                    .transformEnvironment(\.chartAxes) { axes in
                        axes.lineStyleOrder = pairs.map(\.0)
                        for (name, style) in pairs { axes.lineStyles[name] = style }
                    }
                )
            },
            "chartSymbolSizeScale": { view, modifier in
                let (names, written) = scalePairs(modifier)
                let sizes = written.compactMap { ChartValues.number($0).map(Double.init) }
                if modifier.layoutContent["mapping"] != nil {
                    return mapped(view, modifier) { view, run in
                        let size = { (name: String) -> CGFloat in ChartValues.number(run(name)) ?? 30 }
                        let scaled =
                            modifier.arguments["domain"] == nil
                            ? AnyView(view.chartSymbolSizeScale(mapping: size))
                            : AnyView(view.chartSymbolSizeScale(domain: names, mapping: size))
                        return AnyView(
                            scaled.transformEnvironment(\.chartAxes) { axes in
                                (axes.sizeOrder, axes.sizeMapping) = (
                                    names, { ChartValues.number(run($0)).map(Double.init) }
                                )
                            }
                        )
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
                    return AnyView(
                        view.chartSymbolSizeScale(domain: domain, range: low...high)
                            .transformEnvironment(\.chartAxes) {
                                ($0.sizeRange, $0.sizeDomain) = (low...high, domain)
                            }
                    )
                }
                if modifier.arguments["domain"] == nil, modifier.arguments["pairs"] == nil, let low = sizes.min(),
                    let high = sizes.max()
                {
                    return AnyView(
                        view.chartSymbolSizeScale(range: low...high).transformEnvironment(\.chartAxes) {
                            $0.sizeRange = low...high
                        }
                    )
                }
                // The names alone, sizes by their order: none for the first up to the largest for the last, as names
                // are sized with no scale. Swift Charts traps on names with no range (iOS 27 and macOS 27, measured).
                if modifier.arguments["range"] == nil, modifier.arguments["pairs"] == nil {
                    let share = { (name: String) -> CGFloat in
                        names.count > 1 ? CGFloat(names.firstIndex(of: name) ?? 0) / CGFloat(names.count - 1) : 1
                    }
                    return AnyView(
                        view.chartSymbolSizeScale(domain: names) { (name: String) in Self.largestSymbol * share(name) }
                            .transformEnvironment(\.chartAxes) { $0.sizeOrder = names }
                    )
                }
                let pairs = Array(zip(names, sizes))
                let mapped = Dictionary(pairs) { first, _ in first }
                return AnyView(
                    view.chartSymbolSizeScale(domain: pairs.map(\.0)) { (name: String) in CGFloat(mapped[name] ?? 30) }
                        .transformEnvironment(\.chartAxes) { axes in
                            axes.sizeOrder = pairs.map(\.0)
                            for (name, size) in pairs { axes.sizes[name] = size }
                        }
                )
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
                        .transformEnvironment(\.chartAxes) { $0.xTitle = Self.title(modifier) }
                    )
                }
                return AnyView(
                    view.chartXAxisLabel(
                        ChartValues.string(modifier.arguments["label"]) ?? "",
                        position: ChartValues.annotationPosition(modifier.arguments["position"]),
                        alignment: ChartValues.alignment(modifier.arguments["alignment"]) ?? .center,
                        spacing: ChartValues.number(modifier.arguments["spacing"])
                    )
                    .transformEnvironment(\.chartAxes) { $0.xTitle = Self.title(modifier) }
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
                        .transformEnvironment(\.chartAxes) { $0.yTitle = Self.title(modifier) }
                    )
                }
                return AnyView(
                    view.chartYAxisLabel(
                        ChartValues.string(modifier.arguments["label"]) ?? "",
                        position: ChartValues.annotationPosition(modifier.arguments["position"]),
                        alignment: ChartValues.alignment(modifier.arguments["alignment"]) ?? .center,
                        spacing: ChartValues.number(modifier.arguments["spacing"])
                    )
                    .transformEnvironment(\.chartAxes) { $0.yTitle = Self.title(modifier) }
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
            let kind: String? = if case .symbol(let symbol)? = binding, case .string(let kind)? = symbol.arguments["kind"] { kind } else { nil }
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

    /// `0...4`, `[start, end]` or categories in order.
    enum ChartDomain {
        case numbers(ClosedRange<Double>)
        case dates(ClosedRange<Date>)
        case categories([String])
        /// `.automatic(includesZero: false)`.
        case automatic(includesZero: Bool)

        init?(_ value: ChartValue?) {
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
    struct ChartAxes {
        var x: [ChartNode]?
        /// The card's text's three levels where it reads on a background or a field (`ReadableOn`), which the engine's
        /// marks take as Swift Charts' take the foreground style's (`EngineChart.markColor`); nil on the plain panel.
        var ink: [Color]?
        /// `chartOverlay`, `chartBackground` and `chartGesture`, in the order written, for the engine to draw
        /// with its own proxy; and `chartPlotStyle`'s plot.
        var overlays: [ChartLayer] = []
        var plotStyle: ChartNode?
        /// `chartXScale(domain: .automatic(includesZero: false))` and y's: whether the scale takes in 0, as it does
        /// unless the card says.
        var xIncludesZero = true
        var yIncludesZero = true
        /// `chartXAxisStyle { axis in … }` and y's: each axis's area, as large as the plot, its modifiers.
        var axisStyles: [ChartNode] = []
        var y: [ChartNode]?
        /// Number domains given with chartXScale and chartYScale.
        var xDomain: ClosedRange<Double>?
        var yDomain: ClosedRange<Double>?
        /// A date domain given with chartXScale: how far the engine's x reaches.
        var xDates: ClosedRange<Date>?
        /// Scale types given with those domains: log and the like.
        var xType: ScaleType?
        var yType: ScaleType?
        /// Whether the type is log, where nothing sits at zero or below.
        var xLog = false
        var yLog = false
        /// `range: .plotDimension(…)`: room left at the plot's start and end along x and y, in points.
        var xPadding: (Double, Double)?
        var yPadding: (Double, Double)?
        /// `chartYScale(type:)` other than linear, as the engine lays y out.
        var yWarp: ScaleWarp?
        var xWarp: ScaleWarp?
        /// Scrolling as the card asks; unasked, the chart decides by what fits.
        var scroll: Axis.Set?
        var xVisible: Double?
        var yVisible: Double?
        var xStart: ChartValue?
        var yStart: ChartValue?
        /// `.chartScrollPosition(x: $position)`'s binding, and y's.
        var xPosition: ChartValue?
        var yPosition: ChartValue?
        /// `.chartScrollTargetBehavior(.valueAligned(…))`: where scrolling comes to rest.
        var scrollTarget: ChartScrollTarget?
        /// `.chartXSelection(value: $picked)`'s binding.
        var xSelection: ChartValue?
        var ySelection: ChartValue?
        var angleSelection: ChartValue?
        /// `chartForegroundStyleScale(domain:range:)`'s colors, by series name.
        var styles: [String: Color] = [:]
        /// `chartForegroundStyleScale(range:)`: the colors series take in turn, in place of Swift Charts' own.
        var styleRange: [Color] = []
        /// `chartSymbolScale`, `chartLineStyleScale`, `chartSymbolSizeScale`: each value's shape (its name),
        /// stroke and size; numbers' sizes from `sizeRange`'s low to its high, over `sizeDomain` where given.
        var symbols: [String: String] = [:]
        var lineStyles: [String: StrokeStyle] = [:]
        var sizes: [String: Double] = [:]
        var sizeRange: ClosedRange<Double>?
        var sizeDomain: ClosedRange<Double>?
        /// `chartLegend(.hidden)` and the like.
        var legend: Visibility = .automatic
        /// `chartLegend(position: .bottom) { HStack { … } }`: views in place of the entries.
        var legendContent: ChartViews?
        /// `chartLegend(position: .top, alignment: .center, spacing: 12)`.
        var legendPosition = "automatic"
        var legendAlignment: Alignment?
        var legendSpacing: Double?
        /// `chartXAxis(.hidden)`, `chartYAxis(.hidden)`.
        var xHidden = false
        var yHidden = false
        /// `chartXAxisLabel("Day")`, `chartYAxisLabel("Steps", position: .leading)`.
        var xTitle: Title?
        var yTitle: Title?

        /// An axis's title: what's written, where ("automatic", "top", "leading", …) and how far off.
        struct Title {
            var text: String
            var position: String
            var alignment: Alignment?
            var spacing: Double?
            /// Views written for it in place of text: `chartXAxisLabel { Label("Day", systemImage: "sun.max") }`.
            var content: ChartViews?
        }

        /// A scale's values in the order it takes them, written alone (`chartSymbolScale(domain: ["B", "A"])`) or
        /// with a mapping: its colors, shapes, strokes or sizes in turn by that order, values it doesn't name after.
        var styleOrder: [String] = []
        var symbolOrder: [String] = []
        var lineStyleOrder: [String] = []
        var sizeOrder: [String] = []
        /// `chartSymbolScale(range:)`, `chartLineStyleScale(range:)`: the shapes and strokes values take in turn.
        var symbolRange: [String] = []
        var lineStyleRange: [StrokeStyle] = []
        /// A scale's `mapping:`, the card's closure run for a value where it's drawn: its color, shape (by name),
        /// stroke or size; nil where it gives none.
        var styleMapping: ((String) -> Color?)?
        var symbolMapping: ((String) -> String?)?
        var lineStyleMapping: ((String) -> StrokeStyle?)?
        var sizeMapping: ((String) -> Double?)?

        /// Where a value stands among a scale's: its place in `order`, else after those in the order values come
        /// (`seen`, which holds it).
        static func place(_ value: String, in seen: [String], order: [String]) -> Int {
            if let at = order.firstIndex(of: value) { return at }
            return order.count + (seen.filter { !order.contains($0) }.firstIndex(of: value) ?? 0)
        }

        /// Values in the order a scale takes them: those it names first, in its order, the others as they came.
        static func ordered(_ seen: [String], by order: [String]) -> [String] {
            order.filter(seen.contains) + seen.filter { !order.contains($0) }
        }

        /// A value's shape (`symbol(by:)`): the scale's for it, else its place's among the shapes in turn, the
        /// scale's (`range:`) or Swift Charts'.
        func symbol(of value: String, seen: [String]) -> PointSymbol {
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
        func lineStyle(of value: String, seen: [String]) -> StrokeStyle? {
            if let style = lineStyles[value] ?? lineStyleMapping?(value) { return style }
            guard !lineStyleRange.isEmpty else { return nil }
            return lineStyleRange[Self.place(value, in: seen, order: lineStyleOrder) % lineStyleRange.count]
        }

        func lineStylePlace(of value: String, seen: [String]) -> Int {
            Self.place(value, in: seen, order: lineStyleOrder)
        }

        /// A named value's size (`symbolSize(by:)`) where the scale gives one.
        func size(of name: String) -> Double? { sizes[name] ?? sizeMapping?(name) }
    }

    extension EnvironmentValues {
        @Entry var chartAxes = ChartAxes()
    }

    enum ChartAxis {
        static var collisions: AxisValueLabelCollisionResolution { .greedy(minimumSpacing: 4) }

        /// What an axis plots, which decides how its values read.
        enum Kind {
            case numbers, dates, categories

            /// The first plotted value of the arguments named, in the marks.
            init?(marks: [ChartNode], arguments names: [String]) {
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

        static func content(_ nodes: [ChartNode], kind: Kind?) -> AnyAxisContent {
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
        private static func axisMarks(_ node: ChartNode, kind: Kind?) -> AnyAxisContent {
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
        private static func axisValue(_ value: AxisValue, kind: Kind?) -> ChartValue {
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
        init?(_ value: ChartValue?) {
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

        private var limitBehavior: ValueAlignedLimitBehavior {
            switch limit {
            case "always": .always
            case "never": .never
            default: .automatic
            }
        }

        /// Where a scroll let go `velocity` points a millisecond, coasting to `value`, comes to rest, as Health's
        /// charts settle (HKGraphZoomLevelConfiguration `_snappingStartDateWithStartDate:velocity:…`): let go still,
        /// on the step nearest; moving, on the next step the way it goes; flicked (1.5), on the larger step's next
        /// that way, or one step further past a fast flick (3.2); at most a page from where it started for `.page`.
        /// Dates in seconds since 1970.
        func settle(_ value: Double, from: Double, page: Double, velocity: Double, calendar: Calendar) -> Double {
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
        static func starts(of unit: Calendar.Component, calendar: Calendar = .current) -> ChartScrollTarget {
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

    /// What `chartOverlay`, `chartBackground` or `chartGesture` puts with a chart: its content, given the proxy,
    /// where it goes and how it's aligned.
    struct ChartLayer {
        enum Place { case over, behind, plot }
        var content: ChartViews?
        var alignment: Alignment
        var place: Place

        init(_ modifier: ChartModifier, place: Place) {
            content = modifier.views["content"]
            alignment = ChartValues.alignment(modifier.arguments["alignment"]) ?? (place == .plot ? .topLeading : .center)
            self.place = place
        }
    }

    /// A chart with a layer: Swift Charts' modifier with its proxy; for the engine, handed down for it to draw with
    /// its own (EngineChartFrame).
    struct ChartLayered: View {
        var view: AnyView
        var layer: ChartLayer
        @Environment(\.chartEngine) private var engine
        /// The chart's names along each axis, as it says them (`ChartNamesKey`): Swift Charts' proxy traps on
        /// `xDomain(dataType: String.self)` along an axis of numbers (iOS 27, measured).
        @State private var names = ChartNames()

        var body: some View {
            if engine {
                view.transformEnvironment(\.chartAxes) { $0.overlays.insert(layer, at: 0) }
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

    /// A chart overlay's content, evaluated with the chart's proxy as data: `plotSize`, `plotFrame`, and each
    /// axis as the values at its two ends, so that `position(forX:)` and `position(forY:)` map values linearly,
    /// as ChartProxy does for number and date scales (CardRuntime's Evaluation+ChartProxy).
    struct ChartOverlayView: View {
        var content: ChartViews?
        var proxy: ChartValue

        var body: some View {
            content?.make(proxy) ?? AnyView(EmptyView())
        }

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

        /// An axis's two ends as numbers and, where it reads them, dates: the same values two ways, so
        /// position(forX:) takes a date on the dates and a number on the numbers, as the chart plots them.
        typealias Ends = (start: Double, end: Double, dates: (Double, Double)?)

        static func ends(numbers: (Double?, Double?), dates: (Date?, Date?)) -> Ends? {
            guard let start = numbers.0, let end = numbers.1 else { return nil }
            let dated = dates.0.flatMap { first in
                dates.1.map { (first.timeIntervalSince1970, $0.timeIntervalSince1970) }
            }
            return (start, end, dated)
        }

        /// The proxy as data; `plotAreaSize` and `plotAreaFrame` too, iOS 16's names for `plotSize` and `plotFrame`,
        /// and each axis's names where it holds names (`xDomain(dataType: String.self)`).
        static func value(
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

    /// A scale's mapping, run where the chart asks.
    struct ScaleMapping: ViewModifier {
        let mapping: ChartCallable?
        let scale: @MainActor (AnyView, @escaping (String) -> ChartValue) -> AnyView

        func body(content: Content) -> some View {
            scale(AnyView(content)) { name in mapping?.call([.string(name)]) ?? .null }
        }
    }
#endif
