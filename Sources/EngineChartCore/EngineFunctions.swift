#if canImport(SwiftUI)
    import ChartEngine
    import Foundation

    /// A card's function plots (`ChartFunction`) as the engine draws them: the function run at evenly spaced places
    /// over its `domain:`, else over the chart's x as its marks and `chartXScale(domain:)` set it, else -10 to 10, as
    /// Swift Charts' (iOS 27, measured), and drawn as the marks its values make. A line, or an area under it (from 0)
    /// or between two, parted where the function gives no number; a curve by a parameter in the order of `t`
    /// (`curve`, drawn as it goes, not along x).
    enum EngineFunctions {
        /// Places a function is run at across its domain: about two to a point of a phone's plot, as smooth as Swift
        /// Charts' adaptive sampling draws it (it runs the function some four thousand times for a curve).
        static let samples = 720

        /// The mark a curve by a parameter is drawn as: its points joined in the order they come.
        static let curve = "·CurveMark"

        /// What a function gave at its places last time, kept while its content and domain stay the same: a chart
        /// draws again as it scrolls, is picked or its card changes elsewhere.
        final class Cache {
            struct Key: Hashable {
                var content: ChartCallable
                var low: Double
                var high: Double
            }

            var entries: [Key: [ChartValue]] = [:]
        }

        /// The marks with each function plot as the marks its values make, and the x the functions run over, which
        /// the chart reaches whether they give numbers there or not (`sqrt` over -4...4); the same marks where there's
        /// none. `around` is the chart's x where a function has no domain: the other marks', rounded out as a scale of
        /// numbers is.
        static func expanded(
            _ marks: [ChartNode],
            axes: ChartAxes,
            cache: Cache,
            around: () -> ClosedRange<Double>?
        ) -> (marks: [ChartNode], span: ClosedRange<Double>?) {
            guard marks.contains(where: ChartFunction.holds) else { return (marks, nil) }
            var chartX: ClosedRange<Double>?
            var span: ClosedRange<Double>?
            var kept: [Cache.Key: [ChartValue]] = [:]
            defer { cache.entries = kept }
            let made = marks.enumerated().flatMap { index, node -> [ChartNode] in
                guard ChartFunction.holds(node), let function = node.functions["function"] else { return [node] }
                let parametric = node.arguments["t"] != nil
                let domain: ClosedRange<Double>
                if let written = ChartFunction.domain(node) {
                    domain = written
                } else if parametric {
                    return []
                } else {
                    if chartX == nil { chartX = axes.xDomain ?? around() ?? -10...10 }
                    domain = chartX ?? -10...10
                }
                if !parametric {
                    span =
                        span.map { min($0.lowerBound, domain.lowerBound)...max($0.upperBound, domain.upperBound) }
                        ?? domain
                }
                let key = Cache.Key(content: function, low: domain.lowerBound, high: domain.upperBound)
                let places = (0..<samples).map {
                    domain.lowerBound + (domain.upperBound - domain.lowerBound) * Double($0) / Double(samples - 1)
                }
                let values = cache.entries[key] ?? places.map { function.call([.number($0)]) }
                kept[key] = values
                return Self.drawn(node, index: index, places: places, values: values)
            }
            return (made, span)
        }

        /// The marks one function's values make, parted where it gave no number.
        private static func drawn(_ node: ChartNode, index: Int, places: [Double], values: [ChartValue]) -> [ChartNode]
        {
            let label = { (name: String) in ChartValues.string(node.arguments[name]) ?? "" }
            var made: [ChartNode] = []
            var part = 0
            var parted = true
            for (place, value) in zip(places, values) {
                var arguments: [String: ChartValue]
                let component: String
                switch (node.component, node.arguments["t"] != nil, node.arguments["yStart"] != nil) {
                case ("LinePlot", true, _):
                    let (x, y) = ChartFunction.pair(value, "x", "y")
                    guard x.isFinite, y.isFinite else {
                        parted = true
                        continue
                    }
                    (component, arguments) = (curve, ["x": plotted(label("x"), x), "y": plotted(label("y"), y)])
                case ("AreaPlot", _, true):
                    let (low, high) = ChartFunction.pair(value, "yStart", "yEnd")
                    guard low.isFinite, high.isFinite else {
                        parted = true
                        continue
                    }
                    component = "AreaMark"
                    arguments = [
                        "x": plotted(label("x"), place), "yStart": plotted(label("yStart"), low),
                        "yEnd": plotted(label("yEnd"), high),
                    ]
                default:
                    let y = ChartFunction.number(value)
                    guard y.isFinite else {
                        parted = true
                        continue
                    }
                    component = node.component == "AreaPlot" ? "AreaMark" : "LineMark"
                    arguments = ["x": plotted(label("x"), place), "y": plotted(label("y"), y)]
                }
                if parted, !made.isEmpty { part += 1 }
                parted = false
                // Each run of numbers a line of its own; two functions' areas each on 0, not on each other.
                arguments["series"] = plotted("", "·function \(index) \(part)")
                if component == "AreaMark" {
                    arguments["stacking"] = .symbol(ChartSymbol(type: "MarkStackingMethod", name: "unstacked"))
                }
                var mark = node
                (mark.component, mark.arguments, mark.layoutContent, mark.functions) = (component, arguments, [:], [:])
                mark.id = ChartNodeID(written: node.id.written, elements: node.id.elements + [.number(Double(made.count))])
                made.append(mark)
            }
            return made
        }

        private static func plotted(_ label: String, _ value: Double) -> ChartValue {
            .symbol(
                ChartSymbol(
                    type: "PlottableValue",
                    name: "value",
                    arguments: ["label": .string(label), "value": .number(value)]
                )
            )
        }

        private static func plotted(_ label: String, _ value: String) -> ChartValue {
            .symbol(
                ChartSymbol(
                    type: "PlottableValue",
                    name: "value",
                    arguments: ["label": .string(label), "value": .string(value)]
                )
            )
        }
    }
#endif
