#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI

    /// A chart of `SectorMark`s as the engine draws it, laid out as Swift Charts lays one out (iOS 27,
    /// measured; docs/chart-engine.md §9.5): the pie and its legend together no taller than three
    /// quarters of the chart's width, in its middle; the pie as big as fits above the legend.
    struct EnginePie: View {
        var marks: [ChartNode]
        var axes: ChartAxes
        @Environment(\.chartHostsUIKitViews) private var hostsUIKitViews
        /// The pie's canvas's size, for where its middle is.
        @State private var canvas = CGSize.zero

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
                VStack(alignment: .leading, spacing: 3.2) {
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
                    if !legend.isEmpty { EngineLegend(entries: legend).fixedSize(horizontal: false, vertical: true) }
                    if axes.legend != .hidden, let shades, shades.steps.isEmpty {
                        EngineShadeLegend(shades: shades).fixedSize()
                    }
                }
                // The legend at the bottom, the pie in the middle of what's over it, as large as fits, as Swift
                // Charts' is in any height it's given (ComfortableChart says how high it's asked to be).
                .frame(width: space.size.width, height: space.size.height)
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
