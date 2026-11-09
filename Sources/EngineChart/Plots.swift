#if canImport(SwiftUI)
    public import SwiftUI

    /// A value each of a plot's elements is plotted at, read from the element: `.value("Day", \.date, unit: .day)`.
    public struct PlotValue<Element> {
        let read: (Element) -> ChartValue

        private static func value(_ label: String, unit: Calendar.Component? = nil, _ read: @escaping (Element) -> ChartValue)
            -> Self
        {
            Self { element in
                .member(
                    "PlottableValue",
                    "value",
                    ["label": .string(label), "value": read(element), "unit": unit.map(ChartValue.unit)]
                )
            }
        }

        public static func value<V: BinaryFloatingPoint>(_ label: String, _ path: KeyPath<Element, V>) -> Self {
            value(label) { .number(Double($0[keyPath: path])) }
        }

        public static func value<V: BinaryInteger>(_ label: String, _ path: KeyPath<Element, V>) -> Self {
            value(label) { .number(Double($0[keyPath: path])) }
        }

        public static func value(_ label: String, _ path: KeyPath<Element, String>) -> Self {
            value(label) { .string($0[keyPath: path]) }
        }

        public static func value(_ label: String, _ path: KeyPath<Element, Date>, unit: Calendar.Component? = nil) -> Self {
            value(label, unit: unit) { .date($0[keyPath: path]) }
        }
    }

    /// A plot of many points at once, one mark for each of `data`'s elements, as Swift Charts' vectorized plots
    /// (`BarPlot`, `LinePlot(data, …)`): drawn as one, each element's values read from it.
    public struct DataPlot<Data: RandomAccessCollection> {
        let data: Data
        let component: String
        let form: String
        var arguments: [String: (Data.Element) -> ChartValue]
        var constants: [String: ChartValue]
        var byElement: [(String, String, PlotValue<Data.Element>)] = []

        init(
            _ data: Data,
            _ component: String,
            _ form: String,
            _ arguments: [String: PlotValue<Data.Element>?],
            _ constants: [String: ChartValue?] = [:]
        ) {
            (self.data, self.component, self.form) = (data, component, form)
            self.arguments = arguments.compactMapValues { $0?.read }
            self.constants = constants.compactMapValues { $0 }
        }

        func chartNodes(in place: ChartPlace) -> [ChartNode] {
            data.enumerated().map { index, element in
                var arguments = constants
                for (name, read) in self.arguments { arguments[name] = read(element) }
                return ChartNode(
                    id: place.element(.number(Double(index))).id,
                    component: component,
                    form: form,
                    arguments: arguments,
                    modifiers: [ChartModifier(name: ChartNode.plotted)]
                        + byElement.map { name, argument, value in
                            ChartModifier(name: name, arguments: [argument: value.read(element)])
                        }
                )
            }
        }
    }

    /// A plot of each of `data`'s elements: its marks, and modifiers by each element's value.
    public protocol ElementPlot: ChartContent {
        associatedtype Data: RandomAccessCollection
        var plot: DataPlot<Data> { get set }
    }

    extension ElementPlot {
        public func chartNodes(in place: ChartPlace) -> [ChartNode] { plot.chartNodes(in: place) }

        private func by(_ name: String, _ value: PlotValue<Data.Element>) -> Self {
            var content = self
            content.plot.byElement.append((name, "by", value))
            return content
        }

        /// Styled by each element's value: a series of its own for each.
        public func foregroundStyle(by value: PlotValue<Data.Element>) -> Self { by("foregroundStyle", value) }
        public func symbol(by value: PlotValue<Data.Element>) -> Self { by("symbol", value) }
        public func symbolSize(by value: PlotValue<Data.Element>) -> Self { by("symbolSize", value) }
        public func lineStyle(by value: PlotValue<Data.Element>) -> Self { by("lineStyle", value) }
        public func position(by value: PlotValue<Data.Element>) -> Self { by("position", value) }
    }

    /// Bars for each of `data`'s elements, drawn as one plot.
    public struct BarPlot<Data: RandomAccessCollection>: ElementPlot {
        public var plot: DataPlot<Data>

        public init(
            _ data: Data,
            x: PlotValue<Data.Element>? = nil,
            y: PlotValue<Data.Element>? = nil,
            width: MarkDimension = .automatic,
            stacking: MarkStackingMethod = .standard
        ) {
            plot = DataPlot(
                data,
                "BarMark",
                "BarMark(x:y:width:stacking:)",
                ["x": x, "y": y],
                ["width": width.value, "stacking": stacking.value]
            )
        }

        /// Bars from `yStart` to `yEnd`.
        public init(
            _ data: Data,
            x: PlotValue<Data.Element>,
            yStart: PlotValue<Data.Element>,
            yEnd: PlotValue<Data.Element>,
            width: MarkDimension = .automatic
        ) {
            plot = DataPlot(
                data,
                "BarMark",
                "BarMark(x:yStart:yEnd:width:)",
                ["x": x, "yStart": yStart, "yEnd": yEnd],
                ["width": width.value]
            )
        }
    }

    public struct PointPlot<Data: RandomAccessCollection>: ElementPlot {
        public var plot: DataPlot<Data>

        public init(_ data: Data, x: PlotValue<Data.Element>? = nil, y: PlotValue<Data.Element>? = nil) {
            plot = DataPlot(data, "PointMark", "PointMark(x:y:)", ["x": x, "y": y])
        }
    }

    public struct RulePlot<Data: RandomAccessCollection>: ElementPlot {
        public var plot: DataPlot<Data>

        public init(
            _ data: Data,
            x: PlotValue<Data.Element>? = nil,
            yStart: PlotValue<Data.Element>? = nil,
            yEnd: PlotValue<Data.Element>? = nil
        ) {
            plot = DataPlot(data, "RuleMark", "RuleMark(x:yStart:yEnd:)", ["x": x, "yStart": yStart, "yEnd": yEnd])
        }
    }

    public struct RectanglePlot<Data: RandomAccessCollection>: ElementPlot {
        public var plot: DataPlot<Data>

        public init(
            _ data: Data,
            xStart: PlotValue<Data.Element>? = nil,
            xEnd: PlotValue<Data.Element>? = nil,
            yStart: PlotValue<Data.Element>? = nil,
            yEnd: PlotValue<Data.Element>? = nil
        ) {
            plot = DataPlot(
                data,
                "RectangleMark",
                "RectangleMark(xStart:xEnd:yStart:yEnd:)",
                ["xStart": xStart, "xEnd": xEnd, "yStart": yStart, "yEnd": yEnd]
            )
        }
    }

    /// A line through each of `data`'s elements (a line for each `series`), or a function's curve.
    public struct LinePlot<Data: RandomAccessCollection>: ElementPlot {
        public var plot: DataPlot<Data>
        var function: FunctionPlot?

        public init(
            _ data: Data,
            x: PlotValue<Data.Element>,
            y: PlotValue<Data.Element>,
            series: PlotValue<Data.Element>? = nil
        ) {
            plot = DataPlot(data, "LineMark", "LineMark(x:y:series:)", ["x": x, "y": y, "series": series])
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] {
            function?.chartNodes(in: place) ?? plot.chartNodes(in: place)
        }
    }

    /// An area under each of `data`'s elements (or between two values of each), or under a function's curve.
    public struct AreaPlot<Data: RandomAccessCollection>: ElementPlot {
        public var plot: DataPlot<Data>
        var function: FunctionPlot?

        public init(
            _ data: Data,
            x: PlotValue<Data.Element>,
            y: PlotValue<Data.Element>,
            stacking: MarkStackingMethod = .standard
        ) {
            plot = DataPlot(data, "AreaMark", "AreaMark(x:y:stacking:)", ["x": x, "y": y], ["stacking": stacking.value])
        }

        public init(_ data: Data, x: PlotValue<Data.Element>, yStart: PlotValue<Data.Element>, yEnd: PlotValue<Data.Element>) {
            plot = DataPlot(data, "AreaMark", "AreaMark(x:yStart:yEnd:)", ["x": x, "yStart": yStart, "yEnd": yEnd])
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] {
            function?.chartNodes(in: place) ?? plot.chartNodes(in: place)
        }
    }

    // MARK: Functions

    /// A function plotted where the chart draws it, as Swift Charts' function plots: a curve `y = f(x)` over `domain`
    /// (the chart's x where none is given), a curve by a parameter (`t:`), an area under one or between two. A value
    /// that isn't a number (`.nan`) leaves a gap.
    struct FunctionPlot: ChartContent {
        let component: String
        let form: String
        let arguments: [String: ChartValue]
        let function: @Sendable (Double) -> ChartValue

        func chartNodes(in place: ChartPlace) -> [ChartNode] {
            let function = function
            return [
                ChartNode(
                    id: place.id,
                    component: component,
                    form: form,
                    arguments: arguments,
                    functions: [
                        "function": ChartCallable(key: ChartKeys.next()) { arguments in function(arguments.first?.number ?? .nan) }
                    ]
                )
            ]
        }
    }

    private func written(_ labels: [String: String], _ domain: ClosedRange<Double>?) -> [String: ChartValue] {
        var arguments = labels.mapValues(ChartValue.string)
        if let domain { arguments["domain"] = .array([.number(domain.lowerBound), .number(domain.upperBound)]) }
        return arguments
    }

    extension LinePlot where Data == [Never] {
        /// A curve `y = f(x)` over `domain`, the chart's x where none is given.
        public init(x: String, y: String, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
            plot = DataPlot([], "LineMark", "", [:])
            self.function = FunctionPlot(
                component: "LinePlot",
                form: "LinePlot(x:y:domain:function:)",
                arguments: written(["x": x, "y": y], domain),
                function: { .number(function($0)) }
            )
        }

        /// A curve by a parameter: `(x, y)` at each `t` over `domain`.
        public init(
            x: String,
            y: String,
            t: String,
            domain: ClosedRange<Double>,
            function: @escaping @Sendable (Double) -> (x: Double, y: Double)
        ) {
            plot = DataPlot([], "LineMark", "", [:])
            self.function = FunctionPlot(
                component: "LinePlot",
                form: "LinePlot(x:y:t:domain:function:)",
                arguments: written(["x": x, "y": y, "t": t], domain),
                function: { t in
                    let (x, y) = function(t)
                    return .object(["x": .number(x), "y": .number(y)])
                }
            )
        }
    }

    extension AreaPlot where Data == [Never] {
        /// The area under a curve `y = f(x)` over `domain`.
        public init(x: String, y: String, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
            plot = DataPlot([], "AreaMark", "", [:])
            self.function = FunctionPlot(
                component: "AreaPlot",
                form: "AreaPlot(x:y:domain:function:)",
                arguments: written(["x": x, "y": y], domain),
                function: { .number(function($0)) }
            )
        }

        /// The area between two curves.
        public init(
            x: String,
            yStart: String,
            yEnd: String,
            domain: ClosedRange<Double>? = nil,
            function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)
        ) {
            plot = DataPlot([], "AreaMark", "", [:])
            self.function = FunctionPlot(
                component: "AreaPlot",
                form: "AreaPlot(x:yStart:yEnd:domain:function:)",
                arguments: written(["x": x, "yStart": yStart, "yEnd": yEnd], domain),
                function: { x in
                    let (low, high) = function(x)
                    return .object(["yStart": .number(low), "yEnd": .number(high)])
                }
            )
        }
    }
#endif
