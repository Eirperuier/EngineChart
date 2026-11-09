#if canImport(Charts)
    import Charts
    import SwiftUI

    /// Interacting with a chart: `.chartGesture { proxy in … }` over the plot, `.chartPlotStyle { plot in … }`
    /// and `.chartXSelection(range:)` (StandardCatalog+ChartInteraction).
    extension ChartTables {
        static let chartInteractionModifiers: [String: Modifier] = [
            // A clear plot-sized view with the gesture (Lowering+ChartInteraction), over the plot: its
            // locations are the plot's, as `proxy.value(atX:)` reads them.
            // Over the plot, the gesture's locations the plot's (ChartLayered).
            "chartGesture": { view, modifier in
                AnyView(ChartLayered(view: view, layer: ChartLayer(modifier, place: .plot)))
            },
            // The plot's modifiers, compiled onto an EmptyView, put on the plot.
            "chartPlotStyle": { view, modifier in
                guard let node = modifier.content["content"]?.first else { return view }
                // The engine styles its plot itself (EngineChartFrame).
                return AnyView(
                    view.chartPlotStyle { plot in PlotStyled(plot: plot, restyle: node.restyle) }
                        .transformEnvironment(\.chartAxes) { $0.plotStyle = node }
                )
            },
            // The axis's area, as large as the plot, given its modifiers: Swift Charts' own; the engine draws its
            // background behind the plot (EngineAxisStyle).
            "chartXAxisStyle": { view, modifier in
                guard let node = modifier.content["content"]?.first else { return view }
                return AnyView(
                    view.chartXAxisStyle { axis in PlotStyled(plot: axis, restyle: node.restyle) }
                        .transformEnvironment(\.chartAxes) { $0.axisStyles.append(node) }
                )
            },
            "chartYAxisStyle": { view, modifier in
                guard let node = modifier.content["content"]?.first else { return view }
                return AnyView(
                    view.chartYAxisStyle { axis in PlotStyled(plot: axis, restyle: node.restyle) }
                        .transformEnvironment(\.chartAxes) { $0.axisStyles.append(node) }
                )
            },
        ]
    }

    /// The plot, with what `.chartPlotStyle { plot in plot.… }` gave it.
    struct PlotStyled<Plot: View>: View {
        var plot: Plot
        /// What the chart's modifier does to it, as written.
        var restyle: ChartRestyle?

        var body: some View {
            restyle?.apply(AnyView(plot)) ?? AnyView(plot)
        }
    }

    extension ChartView {
        /// Whether the marks plot dates along x (up y where asked), the first that plots anything there saying.
        static func datesAlongX(_ marks: [ChartNode], arguments: [String] = ["x", "xStart"]) -> Bool {
            for mark in marks {
                for argument in arguments {
                    guard case .symbol(let symbol)? = mark.arguments[argument], symbol.name == "value",
                        let datum = Plots.datum(symbol.arguments["value"])
                    else { continue }
                    if case .date = datum { return true }
                    return false
                }
            }
            return false
        }
    }

    extension EnvironmentValues {
        /// `.chartXSelection(range: $span)`'s binding, for the chart under it, which knows whether its
        /// x axis holds dates or numbers.
        @Entry var chartRangeSelection: ChartValue? = nil
        /// `.chartYSelection(range: $span)`'s, up y.
        @Entry var chartYRangeSelection: ChartValue? = nil
    }

    /// `.chartXSelection(range:)` on a chart of `dates` or numbers along x: the span two fingers hold, as
    /// `{lowerBound, upperBound}`, nil once they lift; `.chartYSelection(range:)`'s up y, of `yDates` or numbers.
    struct ChartRangeSelection: ViewModifier {
        var dates: Bool
        var yDates = false
        @Environment(\.chartRangeSelection) private var binding
        @Environment(\.chartYRangeSelection) private var yBinding

        func body(content: Content) -> some View {
            let along = alongX(content)
            if let value = yBinding.flatMap({ ChartValues.binding($0) }) {
                if yDates {
                    along.chartYSelection(
                        range: Binding<ClosedRange<Date>?>(
                            get: { Self.bounds(value.wrappedValue) { ChartValues.date($0) } },
                            set: {
                                value.wrappedValue = Self.range(
                                    $0.map { (ChartValues.moment($0.lowerBound), ChartValues.moment($0.upperBound)) }
                                )
                            }
                        )
                    )
                } else {
                    along.chartYSelection(
                        range: Binding<ClosedRange<Double>?>(
                            get: { Self.bounds(value.wrappedValue) { $0.number } },
                            set: {
                                value.wrappedValue = Self.range(
                                    $0.map { (.number($0.lowerBound), .number($0.upperBound)) }
                                )
                            }
                        )
                    )
                }
            } else {
                along
            }
        }

        /// The span along x where it's asked for.
        @ViewBuilder private func alongX(_ content: Content) -> some View {
            if let value = binding.flatMap({ ChartValues.binding($0) }) {
                if dates {
                    content.chartXSelection(
                        range: Binding<ClosedRange<Date>?>(
                            get: {
                                Self.bounds(value.wrappedValue) { ChartValues.date($0) }
                            },
                            set: {
                                value.wrappedValue = Self.range(
                                    $0.map { (ChartValues.moment($0.lowerBound), ChartValues.moment($0.upperBound)) }
                                )
                            }
                        )
                    )
                } else {
                    content.chartXSelection(
                        range: Binding<ClosedRange<Double>?>(
                            get: { Self.bounds(value.wrappedValue) { $0.number } },
                            set: {
                                value.wrappedValue = Self.range(
                                    $0.map { (.number($0.lowerBound), .number($0.upperBound)) }
                                )
                            }
                        )
                    )
                }
            } else {
                content
            }
        }

        private static func bounds<T: Comparable>(_ range: ChartValue, _ read: (ChartValue) -> T?) -> ClosedRange<T>? {
            guard case .object(let fields) = range, let low = fields["lowerBound"].flatMap(read),
                let high = fields["upperBound"].flatMap(read), low <= high
            else { return nil }
            return low...high
        }

        private static func range(_ bounds: (ChartValue, ChartValue)?) -> ChartValue {
            guard let bounds else { return .null }
            return .object(["lowerBound": bounds.0, "upperBound": bounds.1])
        }
    }
#endif
