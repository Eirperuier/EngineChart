#if canImport(Charts)
    import Charts
    import Foundation
    import SwiftUI

    /// Swift Charts' function plots as a card writes them: `LinePlot(x: "x", y: "y", domain: -5...5) { x in sin(x) }`,
    /// a curve by a parameter (`t:`, `{ t in (x: cos(t), y: sin(t)) }`), an area under one or between two
    /// (`{ x in (yStart: …, yEnd: …) }`). The function is the card's code, run for each place it's drawn at
    /// (`CardRuntime.values`); a result that isn't a number (nil) leaves a gap, as `.nan` does in Swift Charts.
    enum ChartFunction {
        static let components: Set<String> = ["LinePlot", "AreaPlot"]

        /// Whether the mark is a function plot; plots over data are their marks already.
        static func holds(_ node: ChartNode) -> Bool {
            components.contains(node.component) && node.functions["function"] != nil
        }

        /// `domain:` as written.
        static func domain(_ node: ChartNode) -> ClosedRange<Double>? {
            guard case .array(let bounds)? = node.arguments["domain"], bounds.count == 2, let low = bounds[0].number,
                let high = bounds[1].number, low <= high
            else { return nil }
            return low...high
        }

        /// A result as a number, `.nan` where it isn't one.
        static func number(_ value: ChartValue?) -> Double { value?.number ?? .nan }

        /// A pair the function gives, by its labels or in order: `(x: …, y: …)`, `(yStart: …, yEnd: …)`.
        static func pair(_ value: ChartValue, _ first: String, _ second: String) -> (Double, Double) {
            (number(value[first] ?? value["0"]), number(value[second] ?? value["1"]))
        }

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
                        let (x, y) = pair(call(t), "x", "y")
                        return (x: x, y: y)
                    }
                )
            case ("LinePlot", false, _):
                return AnyChartContent(
                    erasing: LinePlot(x: label("x"), y: label("y"), domain: domain) { number(call($0)) }
                )
            case ("AreaPlot", _, true):
                return AnyChartContent(
                    erasing: AreaPlot(x: label("x"), yStart: label("yStart"), yEnd: label("yEnd"), domain: domain) {
                        x in
                        let (low, high) = pair(call(x), "yStart", "yEnd")
                        return (yStart: low, yEnd: high)
                    }
                )
            case ("AreaPlot", _, false):
                return AnyChartContent(
                    erasing: AreaPlot(x: label("x"), y: label("y"), domain: domain) { number(call($0)) }
                )
            default:
                return nil
            }
        }
    }

    extension ChartTables {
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
