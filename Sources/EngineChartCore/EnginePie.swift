#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI

    /// A chart of `SectorMark`s as the engine draws it, laid out as Swift Charts lays one out (iOS 27,
    /// measured; docs/chart-engine.md §9.5): its legend where `chartLegend(position:)` puts it, the plot the
    /// rest, the pie as big as fits in the plot's middle (`layout`).
    struct EnginePie: View {
        var marks: [ChartNode]
        var axes: ChartAxes
        /// Where its plot is, for `chartBackground`'s and `chartOverlay`'s proxy (`EngineLayers`).
        var place: EnginePlace? = nil
        @Environment(\.chartHostsUIKitViews) private var hostsUIKitViews
        @Environment(\.displayScale) private var scale
        @Environment(\.colorScheme) private var scheme
        @Environment(\.dynamicTypeSize) private var typeSize
        /// The pie's canvas's size, for where its middle is.
        @State private var canvas = CGSize.zero

        /// Room between a legend down the side and the plot, and over or under it, where none's written.
        static let sideSpacing: CGFloat = 8
        static let spacing: CGFloat = 3.2

        /// Whether the legend goes down the side (`chartLegend(position: .leading)`, `.trailing`): an entry a line.
        static func beside(_ axes: ChartAxes) -> Bool { axes.legendPosition == "leading" || axes.legendPosition == "trailing" }

        /// Where the plot and a legend `legend` big go in a pie chart `size` big, as Swift Charts puts them (iOS 27,
        /// measured: 390 by 200, the legend 79 wide down the trailing side, the plot 0–303 and the legend from 311, the
        /// pie 200 across in the plot's middle; 8 between, or the spacing written): down the side, the legend at its
        /// edge, where its alignment puts it up and down (its top where none is written); over or under, at the
        /// alignment's side (leading where none is written). The plot is the rest.
        static func layout(_ size: CGSize, legend: CGSize?, axes: ChartAxes) -> (plot: CGRect, legend: CGRect?) {
            guard let legend else { return (CGRect(origin: .zero, size: size), nil) }
            let alignment = axes.legendAlignment
            if beside(axes) {
                let spacing = axes.legendSpacing.map { CGFloat($0) } ?? sideSpacing
                let (width, height) = (min(legend.width, size.width), min(legend.height, size.height))
                let y: CGFloat =
                    switch alignment?.vertical {
                    case .center?: (size.height - height) / 2
                    case .bottom?: size.height - height
                    default: 0
                    }
                let plotWidth = max(size.width - width - spacing, 0)
                return axes.legendPosition == "leading"
                    ? (CGRect(x: size.width - plotWidth, y: 0, width: plotWidth, height: size.height), CGRect(x: 0, y: y, width: width, height: height))
                    : (CGRect(x: 0, y: 0, width: plotWidth, height: size.height), CGRect(x: size.width - width, y: y, width: width, height: height))
            }
            let spacing = axes.legendSpacing.map { CGFloat($0) } ?? Self.spacing
            let (width, height) = (min(legend.width, size.width), min(legend.height, size.height))
            let x: CGFloat =
                switch alignment?.horizontal {
                case .center?: (size.width - width) / 2
                case .trailing?: size.width - width
                default: 0
                }
            let plotHeight = max(size.height - height - spacing, 0)
            return axes.legendPosition == "top"
                ? (CGRect(x: 0, y: size.height - plotHeight, width: size.width, height: plotHeight), CGRect(x: x, y: 0, width: width, height: height))
                : (CGRect(x: 0, y: 0, width: size.width, height: plotHeight), CGRect(x: x, y: plotHeight + spacing, width: width, height: height))
        }

        /// One `SectorMark`: its share, radii, inset, corners and color.
        struct Sector {
            var value: Double
            var outer: Sectors.Radius
            var inner: Sectors.Radius
            var inset: Double
            var cornerRadius: Double
            var series: String
            var color: Color?
            var opacity: Double?
        }

        /// Whether the marks are sectors, the chart a pie.
        static func holds(_ marks: [ChartNode]) -> Bool { ChartMarkFacts.survey(marks).sectors }

        static func sectors(_ marks: [ChartNode]) -> [Sector] {
            var found: [Sector] = []
            func radius(_ value: ChartValue?) -> Sectors.Radius {
                switch EngineChart.barWidth(value) {
                case .fixed(let points)?: .fixed(points)
                case .ratio(let ratio)?: .ratio(ratio)
                case .inset(let inset)?: .inset(inset)
                default: .automatic
                }
            }
            func walk(_ nodes: [ChartNode]) {
                for node in nodes {
                    defer { for children in node.content.values { walk(children) } }
                    guard node.component == "SectorMark", case .symbol(let angle)? = node.arguments["angle"],
                        case .number(let value)? = Plots.datum(angle.arguments["value"])
                    else { continue }
                    let style = node.modifiers.last { $0.name == "foregroundStyle" }
                    let series: String =
                        if case .symbol(let by)? = style?.arguments["by"] {
                            ChartValues.string(by.arguments["value"]) ?? Plots.datum(by.arguments["value"]).map { "\($0)" } ?? ""
                        } else { "" }
                    found.append(
                        Sector(
                            value: value, outer: radius(node.arguments["outerRadius"]), inner: radius(node.arguments["innerRadius"]),
                            inset: ChartValues.number(node.arguments["angularInset"]).map(Double.init) ?? 0,
                            cornerRadius: node.modifiers.last { $0.name == "cornerRadius" }
                                .flatMap { ChartValues.number($0.arguments["radius"]) }.map(Double.init) ?? 0,
                            series: series, color: style.flatMap { ChartValues.color($0.arguments["style"]) },
                            opacity: node.modifiers.last { $0.name == "opacity" }.flatMap { $0.arguments["value"]?.number }
                        )
                    )
                }
            }
            walk(marks)
            return found
        }

        /// Each sector's color: its own, its shade, its series' (whether the legend shows or not), else the marks'.
        static func colors(_ sectors: [Sector], _ marks: [ChartNode], axes: ChartAxes) -> [Color] {
            let series = EngineChart.legend(marks, axes: axes)
            let named = Dictionary(series.map { ($0.name, $0.color) }, uniquingKeysWith: { first, _ in first })
            let shades = EngineShades(marks, axes: axes)
            return sectors.map { sector in
                let shade = shades.flatMap { shades in Double(sector.series).map { shades.color(shades.shade($0)) } }
                let color = sector.color ?? shade ?? named[sector.series] ?? EngineChart.markColor(ink: axes.ink)
                return sector.opacity.map { color.opacity($0) } ?? color
            }
        }

        /// The value at `point`, counted clockwise from 12 o'clock round the whole of `total` from `center`.
        static func value(at point: CGPoint, center: CGPoint, total: Double) -> Double {
            let turn = atan2(point.x - center.x, center.y - point.y) / (2 * .pi)
            return (turn < 0 ? turn + 1 : turn) * total
        }

        var body: some View {
            let sectors = Self.sectors(marks)
            let legend = axes.legend == .hidden ? [] : EngineChart.legend(marks, axes: axes)
            let shades = EngineShades(marks, axes: axes)
            let colors = Self.colors(sectors, marks, axes: axes)
            GeometryReader { space in
                if axes.legend != .hidden, let shades, shades.steps.isEmpty {
                    // Styled by numbers: the scale's bar under the pie.
                    VStack(alignment: .leading, spacing: Self.spacing) {
                        shown(sectors, colors)
                        EngineShadeLegend(shades: shades).fixedSize()
                    }
                    .frame(width: space.size.width, height: space.size.height)
                } else {
                    let figure = legend.isEmpty ? nil : EngineLegendFigure(legend: EngineLegend(entries: legend, down: Self.beside(axes)))
                    let traits = StillTraits(scale: scale, scheme: scheme, typeSize: typeSize).chart
                    let measured = figure.map { $0.size(ProposedViewSize(width: space.size.width, height: nil), traits: traits) ?? .zero }
                    let (plot, placed) = Self.layout(space.size, legend: measured, axes: axes)
                    ZStack(alignment: .topLeading) {
                        shown(sectors, colors)
                            .frame(width: plot.width, height: plot.height)
                            .offset(x: plot.minX, y: plot.minY)
                        if let figure, let placed {
                            EngineFigureShown(host: figure)
                                .frame(width: placed.width, height: placed.height)
                                .offset(x: placed.minX, y: placed.minY)
                        }
                    }
                    .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
                    // The plot, for what's over or behind the chart: the pie's whole chart is all there is.
                    .onChange(of: plot, initial: true) {
                        place?.plot = plot
                        place?.chart = CGRect(origin: .zero, size: space.size)
                    }
                }
            }
        }

        /// The sectors, a finger on them picking the value under it.
        private func shown(_ sectors: [Sector], _ colors: [Color]) -> some View {
            EngineFigureShown(host: EnginePieFigure(sectors: sectors, colors: colors))
                .gesture(
                    selecting(total: sectors.map(\.value).reduce(0, +)),
                    isEnabled: axes.angleSelection != nil
                )
                // Held by no finger where state written as it's drawn draws a widget over again.
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: {
                    if hostsUIKitViews { canvas = $0 }
                }
        }

        /// `chartAngleSelection(value:)`: the value under the finger, counted clockwise from 12 o'clock round the
        /// whole of the values (iOS 27, measured: 137° of 10 reads 3.82), nil once it lifts.
        private func selecting(total: Double) -> some Gesture {
            let selection = ChartValues.binding(axes.angleSelection)
            let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            return DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    selection?.wrappedValue = .number(Self.value(at: drag.location, center: center, total: total))
                }
                .onEnded { _ in selection?.wrappedValue = .null }
        }
    }

    /// A pie's sectors as a figure, a shape each, as large as fits in the middle of its bounds.
    struct EnginePieFigure: EngineFigureHost {
        var sectors: [EnginePie.Sector]
        var colors: [Color]

        /// Taking the room they're given.
        func size(_ proposal: ProposedViewSize, traits: ChartTraits) -> CGSize? { nil }

        func figure(in size: CGSize, traits: ChartTraits) -> EngineFigure {
            var figure = EngineFigure()
            let room = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for (index, slice) in Sectors.slices(sectors.map(\.value)).enumerated() where index < colors.count {
                let sector = sectors[index]
                let (outer, inner) = Sectors.radii(outer: sector.outer, inner: sector.inner, room: room)
                let path = Sectors.path(
                    slice,
                    center: center,
                    outer: outer,
                    inner: inner,
                    inset: sector.inset,
                    cornerRadius: sector.cornerRadius
                )
                let fill = traits.resolve(ChartColor(colors[index]))
                figure.elements.append(.shape(path: path, fill: fill, evenOdd: true, stroke: nil, style: StrokeStyle()))
            }
            return figure
        }
    }
#endif
