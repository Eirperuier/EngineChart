#if canImport(Charts) && !NO_SWIFT_CHARTS
    import Charts
    import EngineChartCore
    import SwiftUI

    /// What a chart draws, in order: a mark on its own, or the marks one mark
    /// in a ForEach body made, drawn as one vectorized plot (LinePlot,
    /// AreaPlot, …) over their values. Swift Charts lays out and draws a plot
    /// of many points at once, where each mark costs its own.
    enum ChartPiece: Identifiable {
        case mark(ChartNode)
        case plot(PlotRun)

        enum ID: Hashable {
            case mark(ChartNodeID)
            case plot(AnyHashable)
        }

        var id: ID {
            switch self {
            case .mark(let node): .mark(node.id)
            case .plot(let run): .plot(run.node.id.node)
            }
        }

        /// A chart's marks as it draws them. The marks a ForEach body's mark
        /// made, one for each element, become one plot where they differ
        /// only in their data, drawn where the first of them was, so a body's
        /// marks draw in the body's order; the rest are drawn one by one,
        /// where they were.
        /// Marks at a calendar unit stay one by one, as written: Swift Charts draws a ForEach's bars there each in
        /// its unit's band, a plot's 8 points wide, and none at all at a `.ratio` width (iOS 27, measured).
        static func pieces(_ marks: [ChartNode]) -> [ChartPiece] {
            var groups: [AnyHashable: [ChartNode]] = [:]
            let joining = marks.filter { mark in
                !mark.id.elements.isEmpty && PlotRun.components.contains(mark.component) && joins(mark)
            }
            for mark in joining {
                groups[mark.id.node, default: []].append(mark)
            }
            guard groups.values.contains(where: { $0.count > 1 }) else { return marks.map(ChartPiece.mark) }
            var runs: [AnyHashable: PlotRun] = [:]
            for (node, group) in groups {
                if let run = PlotRun(group) { runs[node] = run }
            }
            var pieces: [ChartPiece] = []
            pieces.reserveCapacity(marks.count - runs.values.reduce(0) { $0 + $1.count } + runs.count)
            for mark in marks {
                guard !mark.id.elements.isEmpty, let run = runs[mark.id.node] else {
                    pieces.append(.mark(mark))
                    continue
                }
                if run.node.id == mark.id { pieces.append(.plot(run)) }
            }
            return pieces
        }
    }

    extension ChartPiece {
        /// Whether a ForEach's mark is drawn in one plot with the rest: all but marks at a calendar unit, which
        /// Swift Charts draws differently one by one; a card's plot (`BarPlot`) always.
        static func joins(_ mark: ChartNode) -> Bool {
            plotted(mark) || (!oneByOne && !atUnits(mark))
        }

        /// Every ForEach's marks drawn one by one, as the card wrote them (FLOO_CHART_MARKS=1): Swift Charts as it
        /// draws the card itself, to set the engine beside (CardLab's EngineParity/charts.py).
        static let oneByOne = ProcessInfo.processInfo.environment["FLOO_CHART_MARKS"] == "1"

        /// A card's plot's mark (`ChartNode.plotted`).
        static func plotted(_ mark: ChartNode) -> Bool { mark.modifiers.contains { $0.name == ChartNode.plotted } }

        /// A mark at a calendar unit, `.value("Day", date, unit: .day)`, or at a bin, `.value("Price", bins[i])`: its band.
        static func atUnits(_ mark: ChartNode) -> Bool {
            ["x", "xStart", "y", "yStart"].contains { name in
                guard case .symbol(let value)? = mark.arguments[name] else { return false }
                return value.arguments["unit"] != nil || Plots.binRange(value.arguments["value"]) != nil
            }
        }
    }

    /// The marks one mark in a ForEach body made, as one plot: the same mark
    /// with the same modifiers and the same arguments but for their values,
    /// each axis's of one kind (numbers, dates or text).
    struct PlotRun {
        /// The first mark: its component, form, arguments and modifiers stand for all.
        let node: ChartNode
        let count: Int
        /// All of them, drawn one by one where no plot takes their shape.
        let marks: [ChartNode]
        /// Each axis's values: x, or xStart and xEnd; y likewise.
        let x: Column
        let y: Column
        /// `series:`, `.foregroundStyle(by:)` and `.position(by:)`: a label and each mark's value.
        let series: Labeled?
        let styles: Labeled?
        let places: Labeled?

        /// Marks that have a vectorized plot.
        static let components: Set<String> = [
            "BarMark", "LineMark", "AreaMark", "PointMark", "RuleMark", "RectangleMark",
        ]
        /// Whether an argument is a mark's data, which differs from mark to mark.
        static func isValue(_ name: String) -> Bool {
            switch name {
            case "x", "xStart", "xEnd", "y", "yStart", "yEnd", "series": true
            default: false
            }
        }
        /// Modifiers a plot takes alike for all its marks.
        static let modifiers: Set<String> = [
            "foregroundStyle", "position", "opacity", "cornerRadius", "lineStyle", "interpolationMethod",
            "symbol", "alignsMarkStylesWithPlotArea", "symbolSize", ChartNode.plotted,
        ]

        struct Labeled: Equatable {
            var label: String
            var values: [String]
        }

        /// An axis's values, slot by slot (x; or xStart, xEnd), mark by mark.
        enum Column {
            case date([String], [[Date]])
            case number([String], [[Double]])
            case text([String], [[String]])

            /// The values of the arguments named in every mark, each of the
            /// label the first mark gives it, all of one kind. With none
            /// named, an axis the marks don't use: numbers, never read.
            init?(_ marks: [ChartNode], _ names: [String]) {
                guard !names.isEmpty else {
                    self = .number([], [Array(repeating: 0, count: marks.count)])
                    return
                }
                var labels: [ChartValue?] = []
                var datums: [[Plots.Datum]] = []
                for name in names {
                    guard case .symbol(let first)? = marks[0].arguments[name], first.name == "value" else {
                        return nil
                    }
                    let label = first.arguments["label"]
                    var slot: [Plots.Datum] = []
                    slot.reserveCapacity(marks.count)
                    for mark in marks {
                        guard case .symbol(let value)? = mark.arguments[name], value.name == "value",
                            value.arguments["label"] == label, let datum = Plots.datum(value.arguments["value"])
                        else { return nil }
                        slot.append(datum)
                    }
                    labels.append(label)
                    datums.append(slot)
                }
                let names = labels.map { ChartValues.string($0) ?? "" }
                switch datums[0][0] {
                case .date:
                    guard let values = Self.all(datums, { if case .date(let date) = $0 { date } else { nil } })
                    else { return nil }
                    self = .date(names, values)
                case .number:
                    guard let values = Self.all(datums, { if case .number(let number) = $0 { number } else { nil } })
                    else { return nil }
                    self = .number(names, values)
                case .text:
                    guard let values = Self.all(datums, { if case .text(let text) = $0 { text } else { nil } })
                    else { return nil }
                    self = .text(names, values)
                }
            }

            private static func all<T>(_ datums: [[Plots.Datum]], _ read: (Plots.Datum) -> T?) -> [[T]]? {
                var slots: [[T]] = []
                for slot in datums {
                    var values: [T] = []
                    values.reserveCapacity(slot.count)
                    for datum in slot {
                        guard let value = read(datum) else { return nil }
                        values.append(value)
                    }
                    slots.append(values)
                }
                return slots
            }

            func accept<V: ColumnVisitor>(_ visitor: V) -> V.Result {
                switch self {
                case .date(let labels, let values): visitor.visit(labels, values)
                case .number(let labels, let values): visitor.visit(labels, values)
                case .text(let labels, let values): visitor.visit(labels, values)
                }
            }
        }

        /// One plot for these marks, nil when they don't make one: fewer
        /// than two, of different marks, with modifiers or arguments other
        /// than their values that differ, a modifier a plot has no
        /// equivalent of, or values of mixed kinds along an axis.
        init?(_ marks: [ChartNode]) {
            guard marks.count > 1, let node = marks.first, Self.components.contains(node.component),
                node.content.isEmpty, node.layoutContent.isEmpty
            else { return nil }
            var series: (label: ChartValue?, values: [String])?
            var styles: (label: ChartValue?, values: [String])?
            var places: (label: ChartValue?, values: [String])?
            if case .symbol(let value)? = node.arguments["series"] {
                guard value.name == "value" else { return nil }
                series = (value.arguments["label"], [])
            }
            // Which modifier gives each mark's style or place, by its index.
            var styleBy: Int?
            var placeBy: Int?
            for (index, modifier) in node.modifiers.enumerated() {
                if PointLabels.places(node, modifier) { continue }
                guard Self.modifiers.contains(modifier.name), modifier.content.isEmpty, modifier.layoutContent.isEmpty
                else { return nil }
                guard modifier.name == "position" || (modifier.name == "foregroundStyle" && modifier.arguments["by"] != nil)
                else { continue }
                guard case .symbol(let by)? = modifier.arguments["by"], by.name == "value" else { return nil }
                if modifier.name == "position" {
                    guard placeBy == nil else { return nil }
                    placeBy = index
                    places = (by.arguments["label"], [])
                } else {
                    guard styleBy == nil else { return nil }
                    styleBy = index
                    styles = (by.arguments["label"], [])
                }
            }
            for mark in marks {
                guard mark.component == node.component, mark.form == node.form,
                    mark.content.isEmpty, mark.layoutContent.isEmpty,
                    mark.arguments.count == node.arguments.count, mark.modifiers.count == node.modifiers.count
                else { return nil }
                for (name, value) in node.arguments where !Self.isValue(name) {
                    guard mark.arguments[name] == value else { return nil }
                }
                for (index, modifier) in mark.modifiers.enumerated() {
                    let first = node.modifiers[index]
                    if index == styleBy || index == placeBy {
                        guard modifier.name == first.name, modifier.form == first.form,
                            modifier.arguments.count == first.arguments.count,
                            case .symbol(let by)? = modifier.arguments["by"], by.name == "value",
                            case .text(let text)? = Plots.datum(by.arguments["value"])
                        else { return nil }
                        for (name, value) in first.arguments where name != "by" {
                            guard modifier.arguments[name] == value else { return nil }
                        }
                        if index == styleBy {
                            guard by.arguments["label"] == styles?.label else { return nil }
                            styles?.values.append(text)
                        } else {
                            guard by.arguments["label"] == places?.label else { return nil }
                            places?.values.append(text)
                        }
                    } else if PointLabels.places(node, first) {
                        guard modifier.name == first.name else { return nil }
                    } else {
                        guard modifier == first else { return nil }
                    }
                }
                if let label = series?.label {
                    guard case .symbol(let value)? = mark.arguments["series"], value.name == "value",
                        value.arguments["label"] == label
                    else { return nil }
                    series?.values.append(ChartValues.string(value.arguments["value"]) ?? "")
                }
            }
            let arguments = node.arguments
            let xs = arguments["xStart"] != nil ? ["xStart", "xEnd"] : arguments["x"] != nil ? ["x"] : []
            let ys = arguments["yStart"] != nil ? ["yStart", "yEnd"] : arguments["y"] != nil ? ["y"] : []
            guard let x = Column(marks, xs), let y = Column(marks, ys) else { return nil }
            func labeled(_ part: (label: ChartValue?, values: [String])?) -> Labeled? {
                part.map { Labeled(label: ChartValues.string($0.label) ?? "", values: $0.values) }
            }
            self.node = node
            self.count = marks.count
            self.marks = marks
            self.x = x
            self.y = y
            self.series = labeled(series)
            self.styles = labeled(styles)
            self.places = labeled(places)
        }

        /// The plot, with the first mark's modifiers; nil for a shape of
        /// arguments no plot takes.
        @MainActor func content() -> AnyChartContent? {
            guard let plot = x.accept(OpenRunX(run: self)) else { return nil }
            return node.modifiers.reduce(plot) { plot, modifier in
                // Given each mark's value in the plot, or placed by PointLabels.
                if modifier.name == "position" || (modifier.name == "foregroundStyle" && modifier.arguments["by"] != nil)
                    || PointLabels.places(node, modifier)
                {
                    return plot
                }
                return SwiftChartsTables.markModifiers[modifier.name]?(plot, modifier) ?? plot
            }
        }

        /// `stacking: .unstacked`, as MarkShape reads it.
        fileprivate var stacking: MarkStackingMethod {
            guard case .symbol(let symbol)? = node.arguments["stacking"] else { return .standard }
            switch symbol.name {
            case "normalized": return .normalized
            case "center": return .center
            case "unstacked": return .unstacked
            default: return .standard
            }
        }

        fileprivate func dimension<E>(_ name: String) -> MarkDimensions<E> {
            ChartValues.markDimensions(node.arguments[name])
        }
    }

    protocol ColumnVisitor {
        associatedtype Result
        func visit<P: Plottable>(_ labels: [String], _ values: [[P]]) -> Result
    }

    /// One mark's values in a plot. An axis with one slot has it twice.
    /// Only its values, so a plot of numbers reads plain numbers.
    struct PlotRow<X: Plottable, Y: Plottable> {
        var x0: X
        var x1: X
        var y0: Y
        var y1: Y
    }

    /// One mark's values with its series, style and place.
    struct KeyedPlotRow<X: Plottable, Y: Plottable> {
        var x0: X
        var x1: X
        var y0: Y
        var y1: Y
        var series: String
        var style: String
        var place: String
    }

    private struct OpenRunX: ColumnVisitor {
        let run: PlotRun

        func visit<X: Plottable>(_ labels: [String], _ values: [[X]]) -> AnyChartContent? {
            run.y.accept(OpenRunY(run: run, xLabels: labels, xs: values))
        }
    }

    private struct OpenRunY<X: Plottable>: ColumnVisitor {
        let run: PlotRun
        let xLabels: [String]
        let xs: [[X]]

        func visit<Y: Plottable>(_ labels: [String], _ ys: [[Y]]) -> AnyChartContent? {
            let x0 = xs[0]
            let x1 = xs[xs.count - 1]
            let y0 = ys[0]
            let y1 = ys[ys.count - 1]
            let indices = 0..<run.count
            if run.series == nil, run.styles == nil, run.places == nil {
                typealias Row = PlotRow<X, Y>
                return PlotBuild(
                    run: run,
                    rows: indices.map { Row(x0: x0[$0], x1: x1[$0], y0: y0[$0], y1: y1[$0]) },
                    x: .value(xLabels.first ?? "", \Row.x0),
                    xEnd: .value(xLabels.last ?? "", \Row.x1),
                    y: .value(labels.first ?? "", \Row.y0),
                    yEnd: .value(labels.last ?? "", \Row.y1),
                    axes: (xLabels.count, labels.count)
                ).content
            }
            typealias Row = KeyedPlotRow<X, Y>
            let series = run.series?.values
            let styles = run.styles?.values
            let places = run.places?.values
            return PlotBuild(
                run: run,
                rows: indices.map {
                    Row(
                        x0: x0[$0], x1: x1[$0], y0: y0[$0], y1: y1[$0],
                        series: series?[$0] ?? "", style: styles?[$0] ?? "", place: places?[$0] ?? ""
                    )
                },
                x: .value(xLabels.first ?? "", \Row.x0),
                xEnd: .value(xLabels.last ?? "", \Row.x1),
                y: .value(labels.first ?? "", \Row.y0),
                yEnd: .value(labels.last ?? "", \Row.y1),
                axes: (xLabels.count, labels.count),
                series: run.series.map { .value($0.label, \Row.series) },
                style: run.styles.map { .value($0.label, \Row.style) },
                place: run.places.map { .value($0.label, \Row.place) }
            ).content
        }
    }

    /// The plot for a run's mark and the shape of its arguments, as
    /// MarkShape chooses the mark, over its rows.
    private struct PlotBuild<Row, X: Plottable, Y: Plottable> {
        let run: PlotRun
        let rows: [Row]
        let x: PlottableProjection<Row, X>
        let xEnd: PlottableProjection<Row, X>
        let y: PlottableProjection<Row, Y>
        let yEnd: PlottableProjection<Row, Y>
        /// How many of x/xStart/xEnd and of y/yStart/yEnd the marks give.
        let axes: (x: Int, y: Int)
        var series: PlottableProjection<Row, String>? = nil
        var style: PlottableProjection<Row, String>? = nil
        var place: PlottableProjection<Row, String>? = nil

        var content: AnyChartContent? {
            let stacking = run.stacking
            switch (run.node.component, axes.x, axes.y) {
            case ("BarMark", 1, 1):
                let width: MarkDimensions<Row> = run.dimension("width")
                let height: MarkDimensions<Row> = run.dimension("height")
                return finish(BarPlot(rows, x: x, y: y, width: width, height: height, stacking: stacking))
            case ("BarMark", 2, 1):
                return finish(BarPlot(rows, xStart: x, xEnd: xEnd, y: y, height: run.dimension("height")))
            case ("BarMark", 1, 2):
                return finish(BarPlot(rows, x: x, yStart: y, yEnd: yEnd, width: run.dimension("width")))
            // Plotted one way only, across the plot the other.
            case ("BarMark", 1, 0):
                return finish(BarPlot(rows, x: x, width: run.dimension("width"), stacking: stacking))
            case ("BarMark", 0, 1):
                return finish(BarPlot(rows, y: y, height: run.dimension("height"), stacking: stacking))
            case ("BarMark", 2, 0): return finish(BarPlot(rows, xStart: x, xEnd: xEnd))
            case ("BarMark", 0, 2): return finish(BarPlot(rows, yStart: y, yEnd: yEnd))
            case ("LineMark", 1, 1):
                if let series { return finish(LinePlot(rows, x: x, y: y, series: series)) }
                return finish(LinePlot(rows, x: x, y: y))
            case ("AreaMark", 1, 1):
                if let series { return finish(AreaPlot(rows, x: x, y: y, series: series, stacking: stacking)) }
                return finish(AreaPlot(rows, x: x, y: y, stacking: stacking))
            case ("AreaMark", 1, 2):
                if let series { return finish(AreaPlot(rows, x: x, yStart: y, yEnd: yEnd, series: series)) }
                return finish(AreaPlot(rows, x: x, yStart: y, yEnd: yEnd))
            case ("AreaMark", 2, 1):
                if let series { return finish(AreaPlot(rows, xStart: x, xEnd: xEnd, y: y, series: series)) }
                return finish(AreaPlot(rows, xStart: x, xEnd: xEnd, y: y))
            case ("PointMark", 1, 1): return finish(PointPlot(rows, x: x, y: y))
            case ("PointMark", 1, 0): return finish(PointPlot(rows, x: x))
            case ("PointMark", 0, 1): return finish(PointPlot(rows, y: y))
            case ("RuleMark", 1, 0): return finish(RulePlot(rows, x: x))
            case ("RuleMark", 0, 1): return finish(RulePlot(rows, y: y))
            case ("RuleMark", 1, 2): return finish(RulePlot(rows, x: x, yStart: y, yEnd: yEnd))
            case ("RuleMark", 2, 1): return finish(RulePlot(rows, xStart: x, xEnd: xEnd, y: y))
            case ("RuleMark", 2, 0): return finish(RulePlot(rows, xStart: x, xEnd: xEnd))
            case ("RuleMark", 0, 2): return finish(RulePlot(rows, yStart: y, yEnd: yEnd))
            case ("RectangleMark", 2, 2):
                return finish(RectanglePlot(rows, xStart: x, xEnd: xEnd, yStart: y, yEnd: yEnd))
            case ("RectangleMark", 2, 1):
                return finish(RectanglePlot(rows, xStart: x, xEnd: xEnd, y: y, height: run.dimension("height")))
            case ("RectangleMark", 1, 2):
                return finish(RectanglePlot(rows, x: x, yStart: y, yEnd: yEnd, width: run.dimension("width")))
            case ("RectangleMark", 1, 1):
                return finish(
                    RectanglePlot(rows, x: x, y: y, width: run.dimension("width"), height: run.dimension("height"))
                )
            case ("RectangleMark", 2, 0): return finish(RectanglePlot(rows, xStart: x, xEnd: xEnd))
            case ("RectangleMark", 0, 2): return finish(RectanglePlot(rows, yStart: y, yEnd: yEnd))
            case ("RectangleMark", 1, 0): return finish(RectanglePlot(rows, x: x, width: run.dimension("width")))
            case ("RectangleMark", 0, 1): return finish(RectanglePlot(rows, y: y, height: run.dimension("height")))
            default: return nil
            }
        }

        /// Each mark's style and place, from its value.
        private func finish<C: VectorizedChartContent>(_ plot: C) -> AnyChartContent where C.DataElement == Row {
            switch (style, place) {
            case (nil, nil): AnyChartContent(erasing: plot)
            case (let style?, nil): AnyChartContent(erasing: plot.foregroundStyle(by: style))
            case (nil, let place?): AnyChartContent(erasing: plot.position(by: place))
            case (let style?, let place?): AnyChartContent(erasing: plot.foregroundStyle(by: style).position(by: place))
            }
        }
    }

    extension SwiftChartsTables {
        /// A piece of a chart: a mark, or a plot of many; a plot that can't
        /// be drawn as one draws its marks.
        @MainActor static func chartContent(_ piece: ChartPiece) -> AnyChartContent {
            switch piece {
            case .mark(let node): chartContent(node)
            case .plot(let run):
                run.content()
                    ?? AnyChartContent(erasing: ForEach(run.marks.indices, id: \.self) { chartContent(run.marks[$0]) })
            }
        }
    }
#endif
