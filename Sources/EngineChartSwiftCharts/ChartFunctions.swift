#if canImport(Charts) && !NO_SWIFT_CHARTS
    import Charts
    import EngineChartCore
    import Foundation
    import SwiftUI

    extension ChartFunction {
        /// The plot Swift Charts draws for it, the function run where Swift Charts asks.
        static func content(_ node: ChartNode) -> AnyChartContent? {
            guard let function = node.functions["function"] else { return nil }
            let label = { (name: String) in ChartValues.string(node.arguments[name]) ?? "" }
            // One evaluation for all of Swift Charts' calls.
            let call: @Sendable (Double) -> ChartValue = { at in function.call([.number(at)]) }
            let domain = Self.domain(node)
            switch (node.component, node.arguments["t"] != nil, node.arguments["yStart"] != nil) {
            case ("LinePlot", true, _):
                guard let domain else { return nil }
                return AnyChartContent(
                    erasing: LinePlot(x: label("x"), y: label("y"), t: label("t"), domain: domain) { t in
                        let (x, y) = Self.pair(call(t), "x", "y")
                        return (x: x, y: y)
                    }
                )
            case ("LinePlot", false, _):
                return AnyChartContent(
                    erasing: LinePlot(x: label("x"), y: label("y"), domain: domain) { Self.number(call($0)) }
                )
            case ("AreaPlot", _, true):
                return AnyChartContent(
                    erasing: AreaPlot(x: label("x"), yStart: label("yStart"), yEnd: label("yEnd"), domain: domain) {
                        x in
                        let (low, high) = Self.pair(call(x), "yStart", "yEnd")
                        return (yStart: low, yEnd: high)
                    }
                )
            case ("AreaPlot", _, false):
                return AnyChartContent(
                    erasing: AreaPlot(x: label("x"), y: label("y"), domain: domain) { Self.number(call($0)) }
                )
            default:
                return nil
            }
        }
    }

    extension SwiftChartsTables {
        /// A piece of a chart, a function plot run where Swift Charts asks.
        @MainActor static func plottedContent(_ piece: ChartPiece) -> AnyChartContent {
            if case .mark(let node) = piece, ChartFunction.holds(node) {
                guard let plot = ChartFunction.content(node) else {
                    return AnyChartContent(erasing: ChartNothing.content)
                }
                return modified(plot, node)
            }
            return chartContent(piece)
        }
    }
#endif
