#if canImport(UIKit) && !os(watchOS)
    public import SwiftUI
    public import UIKit

    /// A chart drawn with no SwiftUI view around it, where a caller lays out and draws views of its own (the card
    /// engine, docs/engine.md §3.12): its marks and modifiers as written (`ChartNode`, `ChartModifier`), sized as
    /// `ChartView` sizes them and drawn by the engine's view in `view`, as `EngineChartHost` draws it in SwiftUI; the
    /// marks' annotations and their symbols' views placed for the caller to draw (`annotations`), placed again as the
    /// marks move (`moved`), what's under them cut out where they say (`knockOut`). Charts with other views of the
    /// caller's in them (axis titles, a legend, what's over or behind them, a plot's style) or that the card scrolls or
    /// picks from are SwiftUI's still (`supported`).
    @MainActor public final class ChartHost: NSObject {
        /// The view it's drawn in, as large as the chart.
        public let view = UIView()
        private let shown = EngineChart.Coordinator()
        private let place = EnginePlace()
        /// Told as its marks move (scrolled, rescaled), once laid out: for what's placed over them to follow, as SwiftUI's
        /// annotations follow `place`.
        public var moved: (@MainActor () -> Void)? {
            didSet { if moved != nil, !watching { watch() } }
        }
        private var watching = false

        override public init() {
            super.init()
            view.clipsToBounds = false
        }

        private func watch() {
            watching = true
            withObservationTracking {
                _ = place.geometry
            } onChange: { [weak self] in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.moved?()
                    self.watch()
                }
            }
        }

        // MARK: A pie

        private var pie: EngineFigureView<EnginePieFigure>?
        private var pieLegend: EngineFigureView<EngineLegendFigure>?
        private var picking: UILongPressGestureRecognizer?
        /// What a finger on the pie picks (`chartAngleSelection(value:)`), and the whole it counts round.
        private var picked: (selection: Binding<ChartValue>, total: Double)?

        /// A pie as `EnginePie` draws it: its sectors as large as fit in the middle of its plot, its legend where
        /// `chartLegend(position:)` puts it (`EnginePie.layout`); a finger on it picking the value under it, counted round from 12
        /// o'clock, nil once it lifts.
        private func showPie(_ chart: Chart, size: CGSize) {
            for drawn in view.subviews where drawn is EngineChartView { drawn.removeFromSuperview() }
            shown.chart = nil
            let sectors = EnginePie.sectors(chart.marks)
            let figure = EnginePieFigure(sectors: sectors, colors: EnginePie.colors(sectors, chart.marks, axes: chart.axes))
            let pie = pie ?? EngineFigureView(host: figure)
            if pie.superview !== view { view.insertSubview(pie, at: 0) }
            self.pie = pie
            pie.host = figure
            let entries = chart.axes.legend == .hidden ? [] : EngineChart.legend(chart.marks, axes: chart.axes)
            var plot = CGRect(origin: .zero, size: size)
            if entries.isEmpty {
                pieLegend?.removeFromSuperview()
                pieLegend = nil
            } else {
                let legend = EngineLegendFigure(legend: EngineLegend(entries: entries, down: EnginePie.beside(chart.axes)))
                let shown = pieLegend ?? EngineFigureView(host: legend)
                if shown.superview !== view { view.addSubview(shown) }
                pieLegend = shown
                shown.host = legend
                let measured =
                    legend.size(ProposedViewSize(width: size.width, height: nil), traits: ChartTraits(collection: view.traitCollection))
                    ?? .zero
                let (placedPlot, placed) = EnginePie.layout(size, legend: measured, axes: chart.axes)
                plot = placedPlot
                shown.frame = placed ?? .zero
            }
            pie.frame = plot
            if let selection = ChartValues.binding(chart.axes.angleSelection) {
                picked = (selection, sectors.map(\.value).reduce(0, +))
                if picking == nil {
                    let press = UILongPressGestureRecognizer(target: self, action: #selector(pick(_:)))
                    press.minimumPressDuration = 0
                    view.addGestureRecognizer(press)
                    picking = press
                }
            } else {
                picked = nil
                if let picking { view.removeGestureRecognizer(picking) }
                picking = nil
            }
        }

        @objc private func pick(_ press: UILongPressGestureRecognizer) {
            guard let picked, let pie else { return }
            switch press.state {
            case .began, .changed:
                let center = CGPoint(x: pie.frame.midX, y: pie.frame.midY)
                picked.selection.wrappedValue = .number(EnginePie.value(at: press.location(in: view), center: center, total: picked.total))
            default:
                picked.selection.wrappedValue = .null
            }
        }

        private func hidePie() {
            guard pie != nil || pieLegend != nil || picking != nil else { return }
            pie?.removeFromSuperview()
            pieLegend?.removeFromSuperview()
            if let picking { view.removeGestureRecognizer(picking) }
            (pie, pieLegend, picking, picked) = (nil, nil, nil, nil)
        }

        /// What the chart draws cut out around `cuts`, as `EngineKnockouts` cuts it: each outline (in `view`) grown
        /// `width` across it, solid inside (`annotationKnockout(width:)`, HealthUI's outlined strings); shown everywhere
        /// else, past its frame too. None, nothing cut.
        public func knockOut(_ cuts: [(outline: CGPath, width: Double)]) {
            let charts = view.subviews.filter { $0 is EngineChartView }
            guard !cuts.isEmpty else {
                for chart in charts { chart.layer.mask = nil }
                return
            }
            var cut = CGPath(rect: .zero, transform: nil)
            for (outline, width) in cuts {
                let grown = outline.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10)
                cut = cut.union(grown.union(outline))
            }
            let shown = CGPath(rect: view.bounds.insetBy(dx: -1000, dy: -1000), transform: nil).subtracting(cut)
            for chart in charts {
                let mask = chart.layer.mask as? CAShapeLayer ?? CAShapeLayer()
                mask.frame = chart.bounds
                mask.path = shown
                chart.layer.mask = mask
            }
        }

        /// What a chart is drawn from: its marks, its axes and the colors of the text where it reads.
        public struct Chart: Sendable {
            var marks: [ChartNode]
            var axes: ChartAxes

            /// `content` as written in `Chart { … }`, under `modifiers` (as written on it, nearest first), its marks and
            /// axes in `ink` (the text's levels where it reads on a background or a field; nil on the plain panel).
            public init(content: [ChartNode], modifiers: [ChartModifier], ink: [Color]?) {
                marks = ChartMarkFacts.drawn(content)
                var axes = ChartTables.axes(modifiers)
                axes.ink = ink
                self.axes = axes
            }

            /// Whether it ticks as a held finger moves on to another point: not where the card plays its own haptic.
            public var selectionTicks: Bool {
                get { axes.selectionTicks }
                set { axes.selectionTicks = newValue }
            }

            /// Whether it's drawn here: marks and axes only, nothing of the caller's views, nothing picked or scrolled.
            public var supported: Bool { refusal == nil }

            /// Why it isn't drawn here, the first reason found; nil where it is.
            public var refusal: String? { refusals.first }

            /// All that keeps it from being drawn here.
            public var refusals: [String] { Self.refusals(marks, axes) }

            static func refusals(_ marks: [ChartNode], _ axes: ChartAxes) -> [String] {
                var found: [String] = []
                if EnginePie.holds(marks) {
                    // Its sectors and legend drawn here (`ChartHost.showPie`), as `EnginePie` draws them.
                    if axes.legend != .hidden, EngineShades(marks, axes: axes) != nil || axes.legendContent != nil {
                        found.append("a pie's legend of shades or views")
                    }
                    if !axes.overlays.isEmpty { found.append("a pie with views over or behind it") }
                    return found
                }
                if axes.legend != .hidden {
                    if EngineShades(marks, axes: axes) != nil { found.append("a legend of shades") }
                    if axes.legendContent != nil { found.append("a legend of views") }
                    if !EngineChart.legend(marks, axes: axes).isEmpty { found.append("a legend") }
                }
                if axes.overlays.contains(where: { $0.place == .plot }) { found.append("a gesture (chartGesture)") }
                if axes.plotStyle != nil { found.append("a plot style") }
                if !axes.axisStyles.isEmpty { found.append("an axis style") }
                if axes.xTitle != nil || axes.yTitle != nil { found.append("an axis title") }
                if axes.scroll != nil || axes.xPosition != nil || axes.yPosition != nil { found.append("scrolling") }
                return found
            }

            /// Its names of categories up y: as many rows as it may be as high as (`size`).
            public var rows: Int { ChartView.categories(marks, "y") }

            /// Its size for `proposal`, as `ChartView` takes it: the room it's offered; offered all there is, no taller
            /// than reads well, or than its `rows` of names up y take; offered no height, half its width or its rows'
            /// (`ComfortableChart`).
            /// The same for every chart of as many rows, so measured on any thread (a list measures its cards side by
            /// side).
            public nonisolated static func size(width: CGFloat?, height: CGFloat?, rows: Int = 0) -> CGSize {
                let width = width ?? 0
                guard let height else { return CGSize(width: width, height: max(ComfortableChart.natural(width, rows: rows), 1)) }
                if height.isFinite { return CGSize(width: width, height: height) }
                return CGSize(width: width, height: max(ComfortableChart.most(width, rows: rows), 1))
            }
        }

        /// Draws `chart` at `size` in `environment`: the engine's view made the first time, changed after; laid out at
        /// once, so where its marks stand is known (`annotations`).
        public func update(_ chart: Chart, size: CGSize, environment: EnvironmentValues, animated: Bool = false) {
            if view.bounds.size != size { view.bounds.size = size }
            if EnginePie.holds(chart.marks) {
                showPie(chart, size: size)
                return
            }
            hidePie()
            // Along an axis of more categories than fit, as many as do, scrolling through the rest, as `ChartView` has
            // it; x's names measured at once, in the reader's size.
            let names = ChartView.widestName(chart.marks, typeSize: environment.dynamicTypeSize)
            let axes = ChartView.scrolled(chart.axes, chart.marks, size: size, nameWidth: names)
            var drawn = EngineChart(marks: chart.marks, axes: ChartView.engineAxes(axes, chart.marks), place: place)
            // A range picked, handed down as SwiftUI's modifier hands it (`ChartTables.chartViewModifiers`): the chart
            // knows whether its axis holds dates. A value picked is its axes'.
            var given = environment
            if let range = chart.axes.xRangeSelection { given.chartRangeSelection = range }
            if let range = chart.axes.yRangeSelection { given.chartYRangeSelection = range }
            drawn.given = given
            drawn.update(view, shown, animated: animated)
            view.layoutIfNeeded()
        }

        /// The proxy `chartOverlay { proxy in … }` and `chartBackground { proxy in … }` read as `chart` stands now, as
        /// `EngineLayers` makes it for SwiftUI's: the plot's size and frame in `view`, each axis's ends; nil before it's
        /// laid out. Read again as the marks move (`moved`).
        public func proxy(_ chart: Chart) -> ChartValue? {
            guard let geometry = place.geometry, let plot = place.plot else { return nil }
            return EngineLayers.proxy(
                geometry, plot: plot,
                dates: ChartAxis.Kind(marks: chart.marks, arguments: ["x", "xStart"]).map { $0 == .dates } ?? true,
                names: (ChartView.names(chart.marks, "x"), ChartView.names(chart.marks, "y")))
        }

        /// A mark's annotation, or its symbol's view, for the caller to draw what's written in it where it goes.
        public struct Annotation {
            /// The mark it's of, as written.
            public var mark: ChartNodeID
            /// A point's `.symbol { … }` view over its middle, not its annotation: under the annotations, in the chart's
            /// ink where it says no color (`EngineChart.markColor(ink:)`: the text's first level where the chart reads on
            /// a background or a field, else the accent).
            public var symbol: Bool
            /// `annotationKnockout(width:)`: what the chart draws cut out this far across its outline (`knockOut`).
            public var knockout: Double?
            /// The room it's offered: its mark's less its spacing all round, in a bar or a rectangle (`.overlay`); nil
            /// where it's as big as it is.
            public var offered: CGSize?
            fileprivate var annotation: EngineAnnotation
            fileprivate var frame: CGRect
            fileprivate var plot: CGRect
            fileprivate var chart: CGRect

            /// Where it goes, `size` big, in the chart's view: beside its mark as its position and alignment say,
            /// kept in the chart as Swift Charts keeps it (`EngineAnnotations.Placed`).
            public func origin(size: CGSize) -> CGPoint {
                EngineAnnotations.Placed.placed(annotation, size: size, frame: frame, plot: plot, chart: chart)
            }
        }

        /// `chart`'s annotations, each where its mark stands as last drawn, in the order they're drawn (under the
        /// later ones); none where its marks aren't laid out yet. As `EngineAnnotations` places them.
        public func annotations(_ chart: Chart) -> [Annotation] {
            guard let geometry = place.geometry else { return [] }
            let whole = CGRect(origin: .zero, size: view.bounds.size)
            let plot = CGRect(
                x: geometry.left - geometry.paddingStart,
                y: geometry.top,
                width: geometry.plot.width + geometry.paddingStart + geometry.paddingEnd,
                height: geometry.plot.height
            )
            return EngineAnnotation.of(chart.marks).compactMap { annotation in
                guard let mark = annotation.node else { return nil }
                let at = geometry.point(x: annotation.x, y: annotation.y)
                // A mark scrolled out of the plot takes its annotation with it (a rule across it stays).
                let across = if case .across = annotation.mark { true } else { false }
                guard across || (at.x >= plot.minX - 0.5 && at.x <= plot.maxX + 0.5) else { return nil }
                let frame = EngineAnnotations.frame(annotation, at: at, geometry)
                let gap = annotation.spacing ?? 4
                let offered =
                    EngineAnnotations.offersMark(annotation)
                    ? CGSize(width: max(frame.width - 2 * gap, 0), height: max(frame.height - 2 * gap, 0)) : nil
                return Annotation(
                    mark: mark, symbol: annotation.symbol, knockout: annotation.knockout, offered: offered,
                    annotation: annotation, frame: frame, plot: plot, chart: whole)
            }
        }
    }
#endif
