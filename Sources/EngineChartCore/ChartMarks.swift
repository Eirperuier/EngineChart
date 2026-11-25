#if canImport(SwiftUI)
    import ChartEngine
    public import SwiftUI
    #if canImport(UIKit)
        import UIKit
    #endif

    /// A Chart of its marks as written (`ChartNode`s: `BarMark`, `LineMark`… and what holds them), drawn by the
    /// engine; the chart's modifiers are the view's (`chartXScale`, `chartXAxis`…, `ChartTables.chartViewModifiers`).
    public struct ChartView: View {
        var marks: [ChartNode]

        /// A chart of `content`: its marks, and what holds them (`ForEach`).
        public init(content: [ChartNode]) {
            marks = ChartMarkFacts.drawn(content)
        }
        @Environment(\.chartAxes) private var axes
        /// False where WidgetKit draws the card: the engine's chart drawn as SwiftUI's paths and words (EngineStill).
        @Environment(\.chartHostsUIKitViews) private var hostsUIKitViews
        /// Drawn in one pass: measured as it's laid out, nothing written as it's drawn (EngineChartStill);
        /// always off iOS, where the engine's views aren't.
        private var still: Bool {
            #if canImport(UIKit) && !os(watchOS)
                !hostsUIKitViews
            #else
                true
            #endif
        }
        /// The colors of the text where the chart reads on a background or a field.
        @Environment(\.chartInk) private var ink
        /// Its size, to tell how many categories fit along each axis.
        @State private var size = CGSize.zero

        /// The widest name of a category along x, as the axis writes it.
        @State private var nameWidth = 0.0
        /// Where the engine's marks stand, for their annotations.
        @State private var place = EnginePlace()

        /// The least room a category takes along an axis to read: its bar
        /// and a word under it. Along x, wider where its name is.
        nonisolated package static let band = 28.0

        @Environment(\.dynamicTypeSize) private var typeSize

        public var body: some View {
            // The engine draws every chart (docs/chart-engine.md §7): where WidgetKit draws too, its views drawn there
            // as they open (EngineStill).
            if EnginePie.holds(marks) {
                ComfortableChart(rows: 0) { EnginePie(marks: marks, axes: engineAxes(axes), place: place) }
                    .modifier(EngineLayers(layers: axes.overlays, place: place, dates: false))
            } else {
                // `chartPlotStyle`'s plot behind the marks, as high as it says (the x axis's labels under it).
                let height = EnginePlotStyle.height(axes.plotStyle)
                    .map { CGFloat($0 + (axes.xHidden ? 0 : PlotScene.axisHeight)) }
                // As high as reads well where it's offered all there is, its titles and legend in that, as
                // Swift Charts' are.
                ComfortableChart(rows: Self.categories(marks, "y")) {
                    EngineChartFrame(marks: marks, axes: axes, place: place) {
                        ZStack {
                            if still {
                                // Drawn in one pass, nothing measured after it's laid out: the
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
            }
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
            Self.scrolled(axes, marks, size: size ?? self.size, nameWidth: nameWidth ?? self.nameWidth)
        }

        /// `axes` in `size`, x's names `nameWidth` wide: along an axis of more categories than fit, scrolling through as
        /// many as fit (`ChartHost` too).
        package static func scrolled(_ axes: ChartAxes, _ marks: [ChartNode], size: CGSize, nameWidth: Double) -> ChartAxes {
            guard axes.scroll == nil else { return axes }
            let moving = Scrolling(
                axes: axes,
                columns: categories(marks, "x"),
                rows: categories(marks, "y"),
                size: size,
                column: max(band, nameWidth + 8)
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
        package static func widened(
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

        /// How many categories the marks plot along an axis.
        package static func categories(_ marks: [ChartNode], _ argument: String) -> Int {
            names(marks, argument).count
        }

        /// The categories the marks plot along an axis, in the order the
        /// chart places them: as they first come.
        package static func names(_ marks: [ChartNode], _ argument: String) -> [String] {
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

        nonisolated package static func category(_ node: ChartNode, _ argument: String) -> String? {
            guard case .symbol(let symbol)? = node.arguments[argument], symbol.name == "value",
                case .text(let name)? = Plots.datum(symbol.arguments["value"])
            else { return nil }
            return name
        }

    }

    /// How a chart scrolls: as the card says, or, unsaid, along an axis of
    /// categories with more than fit it, as many showing as do (Swift Charts' modifiers for it,
    /// `SwiftChartsScrolling`, the same either way, so a chart that comes to scroll as its marks
    /// stream in isn't made anew).
    @MainActor package struct Scrolling {
        package var axes: ChartAxes
        /// Categories along x and y; none along an axis of numbers or dates.
        package var columns: Int
        package var rows: Int
        package var size: CGSize
        /// The room each category takes across.
        package var column = ChartView.band
        /// Drawn by WidgetKit: it doesn't scroll, and shows only what it
        /// would at its start (`atStart`).
        package var isStill = false

        package var still: Scrolling {
            var still = self
            still.isStill = true
            return still
        }

        /// How many of `count` categories fit `length`; all of them while
        /// it isn't measured yet.
        private func fitting(_ length: CGFloat, _ count: Int, band: Double = ChartView.band) -> Int {
            length > 0 ? max(1, Int(Double(length) / band)) : count
        }

        package var scroll: Axis.Set {
            if isStill { return [] }
            return axes.scroll
                ?? Axis.Set()
                .union(columns > fitting(size.width, columns, band: column) ? .horizontal : [])
                .union(rows > fitting(size.height, rows) ? .vertical : [])
        }

        /// How many categories, or how much of a numeric axis, show at once.
        package var xLength: Double? {
            isStill
                ? nil
                : axes.xVisible
                    ?? (columns > 0 ? Double(min(columns, fitting(size.width, columns, band: column))) : nil)
        }

        package var yLength: Double? {
            isStill ? nil : axes.yVisible ?? (rows > 0 ? Double(min(rows, fitting(size.height, rows))) : nil)
        }

        /// The marks a scroll at its start shows: along an axis of
        /// categories that scrolls, those from the one it starts at, as many
        /// as fit. Marks at no category (a rule across) stay.
        package func atStart(_ marks: [ChartNode]) -> [ChartNode] {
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

        package init(axes: ChartAxes, columns: Int, rows: Int, size: CGSize, column: Double = ChartView.band) {
            (self.axes, self.columns, self.rows, self.size, self.column) = (axes, columns, rows, size, column)
        }
    }

    /// A chart offered all there is (AutoLayout sharing out spare height, a scroll view) is no taller than reads well:
    /// three quarters of its width, or room for each category down its side. Past that, bars and lines only stretch,
    /// so the height beyond goes to what's around it. Offered no height (a card as tall as it draws, a stack measuring
    /// it), it's half its width, or as tall as its categories take: not the 10 points a view offered nothing is,
    /// a line under its axis. Given a height, `.frame(height: 120)` or a stack's share, it takes it, as Swift Charts'
    /// does.
    package struct ComfortableChart: Layout {
        package var rows: Int

        package init(rows: Int) { self.rows = rows }

        package func most(_ width: CGFloat) -> CGFloat { Self.most(width, rows: rows) }

        /// The most it's as high at `width`, `rows` of names up y: on any thread.
        package nonisolated static func most(_ width: CGFloat, rows: Int) -> CGFloat { max(width * 0.75, CGFloat(rows) * 28) }

        /// How high it is at `width` offered no height, `rows` of names up y: on any thread.
        package nonisolated static func natural(_ width: CGFloat, rows: Int) -> CGFloat { max(width * 0.5, CGFloat(rows) * 28) }

        package func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let chart = subviews.first else { return .zero }
            let size = chart.sizeThatFits(proposal)
            guard proposal.width != nil else { return size }
            guard let height = proposal.height else { return CGSize(width: size.width, height: max(Self.natural(size.width, rows: rows), 1)) }
            guard !height.isFinite else { return CGSize(width: size.width, height: min(size.height, max(most(size.width), 1))) }
            return size
        }

        package func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }

    extension ChartView {
        /// The engine's chart with what's drawn behind it and over it: the plot's style and the axes', the marks'
        /// annotations.
        @ViewBuilder fileprivate func drawnByEngine(_ axes: ChartAxes) -> some View {
            let chart = EngineChart(marks: marks, axes: engineAxes(axes), place: place)
            if still {
                // Drawn still, what's behind it and over it drawn with it (EngineChartStill).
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
        /// marks plot (`widened`), as Swift Charts widens them, a model's domain narrower than its data meaning its
        /// data in the chart (cards.md); and the colors of what the card reads on, for its marks (`ChartAxes.ink`).
        fileprivate func engineAxes(_ axes: ChartAxes) -> ChartAxes {
            var axes = Self.engineAxes(axes, marks)
            axes.ink = ink
            return axes
        }

        /// The axes the engine draws `marks` with: each domain given widened to take in what they plot.
        package static func engineAxes(_ axes: ChartAxes, _ marks: [ChartNode]) -> ChartAxes {
            var axes = axes
            axes.xDomain = axes.xDomain.map { widened($0, marks, "x", logarithmic: axes.xLog) }
            axes.yDomain = axes.yDomain.map { widened($0, marks, "y", logarithmic: axes.yLog) }
            return axes
        }

        /// x's widest name as its axis writes it (the second caption), measured at once: for a chart drawn into an
        /// image, where nothing's measured after it's laid out.
        package static func widestName(_ marks: [ChartNode], typeSize: DynamicTypeSize) -> Double {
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
