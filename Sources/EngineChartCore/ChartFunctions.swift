#if canImport(SwiftUI)
    import Foundation

    /// Swift Charts' function plots as a card writes them: `LinePlot(x: "x", y: "y", domain: -5...5) { x in sin(x) }`,
    /// a curve by a parameter (`t:`, `{ t in (x: cos(t), y: sin(t)) }`), an area under one or between two
    /// (`{ x in (yStart: …, yEnd: …) }`). The function is the card's code, run for each place it's drawn at
    /// (`CardRuntime.values`); a result that isn't a number (nil) leaves a gap, as `.nan` does in Swift Charts.
    package enum ChartFunction {
        package static let components: Set<String> = ["LinePlot", "AreaPlot"]

        /// Whether the mark is a function plot; plots over data are their marks already.
        package static func holds(_ node: ChartNode) -> Bool {
            components.contains(node.component) && node.functions["function"] != nil
        }

        /// `domain:` as written.
        package static func domain(_ node: ChartNode) -> ClosedRange<Double>? {
            guard case .array(let bounds)? = node.arguments["domain"], bounds.count == 2, let low = bounds[0].number,
                let high = bounds[1].number, low <= high
            else { return nil }
            return low...high
        }

        /// A result as a number, `.nan` where it isn't one.
        package static func number(_ value: ChartValue?) -> Double { value?.number ?? .nan }

        /// A pair the function gives, by its labels or in order: `(x: …, y: …)`, `(yStart: …, yEnd: …)`.
        package static func pair(_ value: ChartValue, _ first: String, _ second: String) -> (Double, Double) {
            (number(value[first] ?? value["0"]), number(value[second] ?? value["1"]))
        }
    }
#endif
