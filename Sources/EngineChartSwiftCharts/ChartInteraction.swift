#if canImport(Charts) && !NO_SWIFT_CHARTS
    import Charts
    import EngineChartCore
    import SwiftUI

    /// Interacting with a chart in Swift Charts: `.chartGesture { proxy in … }` and `.chartPlotStyle { plot in … }` on its
    /// own modifiers, and `.chartXSelection(range:)`.
    extension SwiftChartsTables {
        static let chartInteractionModifiers: [String: ChartTables.Modifier] = [
            // Over the plot, the gesture's locations the plot's.
            "chartGesture": { view, modifier in
                AnyView(SwiftChartsLayered(view: view, layer: ChartLayer(modifier, place: .plot)))
            },
            "chartPlotStyle": { view, modifier in
                guard let node = modifier.content["content"]?.first else { return view }
                return AnyView(view.chartPlotStyle { plot in PlotStyled(plot: plot, restyle: node.restyle) })
            },
            "chartXAxisStyle": { view, modifier in
                guard let node = modifier.content["content"]?.first else { return view }
                return AnyView(view.chartXAxisStyle { axis in PlotStyled(plot: axis, restyle: node.restyle) })
            },
            "chartYAxisStyle": { view, modifier in
                guard let node = modifier.content["content"]?.first else { return view }
                return AnyView(view.chartYAxisStyle { axis in PlotStyled(plot: axis, restyle: node.restyle) })
            },
        ]
    }

    extension SwiftChartsChart {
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
