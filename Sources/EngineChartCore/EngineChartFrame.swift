#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI

    /// An engine chart with what Swift Charts puts around it, where the card puts it (iOS 27, measured;
    /// docs/chart-engine.md §9.5): the axes' titles (`chartXAxisLabel`, `chartYAxisLabel`) and the
    /// legend (`chartLegend(position:alignment:spacing:)`).
    struct EngineChartFrame<Chart: View>: View {
        var marks: [ChartNode]
        var axes: ChartAxes
        var place: EnginePlace
        @ViewBuilder var chart: Chart

        /// A title's line and the room between it and the chart: Swift Charts' 22 points in all, the line a first
        /// caption's high, its second-caption text in the middle of it (iOS 27, measured).
        static var titleGap: Double { 7.7 }
        static var titleLine: Double { ChartFont.preferredFont(forTextStyle: .caption1).lineHeight }
        /// The legend's room from the chart: under or over it, and beside it.
        static var legendGap: Double { 4 }
        static var legendSideGap: Double { 9 }

        var body: some View {
            let legend = EngineLegend(marks, axes: axes)
            if axes.legend != .hidden, let shades = EngineShades(marks, axes: axes) {
                // Styled by numbers: the scale's bar, under the chart (over it where asked); colors in parts have none.
                if shades.steps.isEmpty {
                    VStack(alignment: .leading, spacing: axes.legendSpacing ?? Self.legendGap) {
                        if axes.legendPosition == "top" { EngineShadeLegend(shades: shades) }
                        titled
                        if axes.legendPosition != "top" { EngineShadeLegend(shades: shades) }
                    }
                } else {
                    titled
                }
            } else if axes.legend == .hidden || legend.entries.isEmpty {
                titled
            } else {
                switch axes.legendPosition {
                case "top":
                    VStack(alignment: .leading, spacing: axes.legendSpacing ?? Self.legendGap) {
                        entries(legend)
                            .frame(maxWidth: .infinity, alignment: axes.legendAlignment ?? .leading)
                            .accessibilityHidden(true)
                        titled
                    }
                case "leading", "trailing":
                    // Down the side, at its top, an entry a line.
                    let side = entries(EngineLegend(marks, axes: axes, down: true))
                        .frame(maxHeight: .infinity, alignment: axes.legendAlignment ?? .top)
                        .accessibilityHidden(true)
                    HStack(alignment: .top, spacing: axes.legendSpacing ?? Self.legendSideGap) {
                        if axes.legendPosition == "leading" { side }
                        titled
                        if axes.legendPosition == "trailing" { side }
                    }
                default:
                    // Under the x axis's labels, as close as Swift Charts puts it.
                    VStack(alignment: .leading, spacing: axes.legendSpacing ?? Self.legendGap) {
                        titled
                        entries(legend)
                            .frame(maxWidth: .infinity, alignment: axes.legendAlignment ?? .leading)
                            .accessibilityHidden(true)
                    }
                }
            }
        }

        /// The chart with its axes' titles: y's over it unless put beside it, x's under it, each
        /// in the middle of the plot (y's over it in the middle of the whole chart).
        @ViewBuilder private var titled: some View {
            let (x, y) = (axes.xTitle, axes.yTitle)
            let side = y.map { $0.position == "leading" || $0.position == "trailing" } ?? false
            VStack(spacing: y?.spacing ?? Self.titleGap) {
                if let y, !side { title(y).frame(maxWidth: .infinity, alignment: y.alignment ?? .center) }
                HStack(spacing: y?.spacing ?? Self.titleGap) {
                    if let y, side, y.position == "leading" { sideTitle(y, under: x) }
                    VStack(spacing: x?.spacing ?? Self.titleGap) {
                        if let x, x.position == "top" { alongPlot(x) }
                        chart
                        if let x, x.position != "top" { alongPlot(x) }
                    }
                    if let y, side, y.position == "trailing" { sideTitle(y, under: x) }
                }
            }
        }

        /// A title's text, or the views written for it, as Swift Charts styles either: the second caption,
        /// secondary (iOS 27, measured: 11 points, as its axes' values), in the middle of a first caption's line.
        private func title(_ title: ChartAxes.Title) -> some View {
            Group {
                if let content = title.content { HeldViews(views: content) } else { Text(title.text) }
            }
            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            .frame(minHeight: Self.titleLine)
        }

        /// The legend's entries, or the views written in their place (`chartLegend { … }`), drawn in the accent
        /// color, the body's size, as Swift Charts draws them (iOS 27, measured: neither the tint nor a series' color).
        @ViewBuilder private func entries(_ legend: EngineLegend) -> some View {
            if let content = axes.legendContent {
                HeldViews(views: content).foregroundStyle(Color.accentColor)
            } else {
                legend
            }
        }

        /// x's title, in the middle of the plot (where its alignment puts it along the plot).
        private func alongPlot(_ title: ChartAxes.Title) -> some View {
            let plot = place.plot
            return self.title(title)
                .frame(width: plot?.width, alignment: title.alignment ?? .center)
                .frame(maxWidth: plot == nil ? .infinity : nil)
                .padding(.leading, plot?.minX ?? 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        /// y's title beside the chart, turned to read down it, either side, in the middle of the plot's height, as
        /// Swift Charts turns it (iOS 27, measured): lower by x's title where that's over the chart.
        private func sideTitle(_ title: ChartAxes.Title, under x: ChartAxes.Title?) -> some View {
            let line = Self.titleLine
            let over = x.map { $0.position == "top" ? Self.titleLine + ($0.spacing ?? Self.titleGap) : 0 } ?? 0
            return self.title(title)
                .fixedSize()
                .rotationEffect(.degrees(90))
                .frame(width: line, height: place.plot?.height)
                .padding(.top, over + (place.plot?.minY ?? 0))
                .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// `chartOverlay`, `chartBackground` and `chartGesture` on an engine chart: over or behind the whole chart, the
    /// gesture's over the plot, each given the engine's proxy (`ChartOverlayView`): the plot's size and frame, and
    /// each axis's values at its ends as it's scrolled and scaled now.
    struct EngineLayers: ViewModifier {
        var layers: [ChartLayer]
        var place: EnginePlace
        /// Whether x reads dates.
        var dates: Bool
        /// Each axis's names, where it holds names (`proxy.xDomain(dataType: String.self)`).
        var names: ([String], [String]) = ([], [])
        nonisolated static let space = "engineChartFrame"

        func body(content: Content) -> some View {
            content
                .coordinateSpace(.named(Self.space))
                .background {
                    ForEach(layers.indices.filter { layers[$0].place == .behind }, id: \.self) { whole(layers[$0]) }
                }
                .overlay {
                    ForEach(layers.indices.filter { layers[$0].place != .behind }, id: \.self) { index in
                        if layers[index].place == .plot { plot(layers[index]) } else { whole(layers[index]) }
                    }
                }
        }

        private func whole(_ layer: ChartLayer) -> some View {
            GeometryReader { geometry in
                ChartOverlayView(content: layer.content, proxy: proxy)
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: layer.alignment)
            }
        }

        private func plot(_ layer: ChartLayer) -> some View {
            let frame = plotFrame ?? .zero
            return ChartOverlayView(content: layer.content, proxy: proxy)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }

        /// The plot in the whole chart.
        private var plotFrame: CGRect? {
            guard let plot = place.plot, let chart = place.chart else { return nil }
            return plot.offsetBy(dx: chart.minX, dy: chart.minY)
        }

        private var proxy: ChartValue {
            guard let frame = plotFrame else { return ChartOverlayView.value(size: .zero, frame: .zero, x: nil, y: nil) }
            // A pie's: its plot, no axes.
            guard let geometry = place.geometry else { return ChartOverlayView.value(size: frame.size, frame: frame, x: nil, y: nil) }
            return Self.proxy(geometry, plot: frame, dates: dates, names: names)
        }

        /// The proxy as a card's code reads it, its marks standing as `geometry` says, the plot at `plot` in the whole
        /// chart (`ChartHost.proxy` too).
        static func proxy(_ geometry: PlotGeometry, plot frame: CGRect, dates: Bool, names: ([String], [String])) -> ChartValue {
            let size = geometry.plot
            let from = geometry.start + geometry.offset / geometry.pitch - geometry.shift
            let to = from + size.width / geometry.pitch
            let (left, right) = (geometry.xWarp?.invert(from) ?? from, geometry.xWarp?.invert(to) ?? to)
            let (top, bottom) = (geometry.warp?.invert(geometry.high) ?? geometry.high, geometry.warp?.invert(geometry.low) ?? geometry.low)
            return ChartOverlayView.value(
                size: size,
                frame: frame,
                names: names,
                x: (left, right, dates ? (left, right) : nil),
                y: (top, bottom, nil)
            )
        }
    }

    /// `chartPlotStyle { plot in … }` on an engine chart: the plot's look drawn behind it, at the plot.
    struct EnginePlotStyle: View {
        var node: ChartNode
        var place: EnginePlace

        var body: some View {
            if let plot = place.plot {
                PlotStyled(plot: Color.clear.frame(width: plot.width, height: plot.height), restyle: node.restyle)
                    .frame(width: plot.width, height: plot.height)
                    .offset(x: plot.minX, y: plot.minY)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }

        /// An axis's style (`chartXAxisStyle { axis in … }`) as the engine draws it: its backgrounds, behind the plot
        /// as Swift Charts' fill the axis's area, as large as the plot. Its frames and paddings, which move Swift
        /// Charts' axis into the plot, aren't followed.
        static func backdrop(_ node: ChartNode) -> ChartNode {
            var backdrop = node
            backdrop.modifiers = node.modifiers.filter { $0.name == "background" }
            return backdrop
        }

        /// The plot's height it gives (`plot.frame(height:)`), as Swift Charts makes the plot that high.
        static func height(_ node: ChartNode?) -> Double? {
            node?.modifiers.last { $0.name == "frame" }.flatMap { ChartValues.number($0.arguments["height"]).map(Double.init) }
        }
    }
#endif