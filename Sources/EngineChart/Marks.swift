#if canImport(SwiftUI)
    public import SwiftUI

    /// A mark as written: its kind (`BarMark`), the form it was written in, and its arguments by name.
    struct WrittenMark: ChartContent {
        var component: String
        var form: String
        var arguments: [String: ChartValue]

        init(_ component: String, _ form: String, _ arguments: [String: ChartValue?]) {
            (self.component, self.form, self.arguments) = (component, form, arguments.compactMapValues { $0 })
        }

        func chartNodes(in place: ChartPlace) -> [ChartNode] {
            [ChartNode(id: place.id, component: component, form: form, arguments: arguments)]
        }
    }

    /// Bars, as Swift Charts' `BarMark`: up from 0 (or stacked on the bars under them) to `y` at `x`; from `yStart` to
    /// `yEnd`; along x in a row of names; across the plot where only one way is written.
    public struct BarMark: ChartContent {
        let mark: WrittenMark

        public init(
            x: PlottableValue? = nil,
            y: PlottableValue? = nil,
            width: MarkDimension = .automatic,
            height: MarkDimension = .automatic,
            stacking: MarkStackingMethod = .standard
        ) {
            mark = WrittenMark(
                "BarMark",
                "BarMark(x:y:width:height:stacking:)",
                ["x": x?.value, "y": y?.value, "width": width.value, "height": height.value, "stacking": stacking.value]
            )
        }

        public init(x: PlottableValue, yStart: PlottableValue, yEnd: PlottableValue, width: MarkDimension = .automatic) {
            mark = WrittenMark(
                "BarMark",
                "BarMark(x:yStart:yEnd:width:)",
                ["x": x.value, "yStart": yStart.value, "yEnd": yEnd.value, "width": width.value]
            )
        }

        public init(xStart: PlottableValue, xEnd: PlottableValue, y: PlottableValue? = nil, height: MarkDimension = .automatic) {
            mark = WrittenMark(
                "BarMark",
                "BarMark(xStart:xEnd:y:height:)",
                ["xStart": xStart.value, "xEnd": xEnd.value, "y": y?.value, "height": height.value]
            )
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { mark.chartNodes(in: place) }
    }

    /// A line through its points in order along x, a line for each `series` (or style by a value).
    public struct LineMark: ChartContent {
        let mark: WrittenMark

        public init(x: PlottableValue, y: PlottableValue, series: PlottableValue? = nil) {
            mark = WrittenMark("LineMark", "LineMark(x:y:series:)", ["x": x.value, "y": y.value, "series": series?.value])
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { mark.chartNodes(in: place) }
    }

    /// An area down from its line to 0 (stacked on those under it), an area for each `series`, or between `yStart`
    /// and `yEnd`; across x from `xStart` to `xEnd` at `y`.
    public struct AreaMark: ChartContent {
        let mark: WrittenMark

        public init(
            x: PlottableValue,
            y: PlottableValue,
            series: PlottableValue? = nil,
            stacking: MarkStackingMethod = .standard
        ) {
            mark = WrittenMark(
                "AreaMark",
                "AreaMark(x:y:series:stacking:)",
                ["x": x.value, "y": y.value, "series": series?.value, "stacking": stacking.value]
            )
        }

        public init(x: PlottableValue, yStart: PlottableValue, yEnd: PlottableValue) {
            mark = WrittenMark("AreaMark", "AreaMark(x:yStart:yEnd:)", ["x": x.value, "yStart": yStart.value, "yEnd": yEnd.value])
        }

        public init(xStart: PlottableValue, xEnd: PlottableValue, y: PlottableValue) {
            mark = WrittenMark("AreaMark", "AreaMark(xStart:xEnd:y:)", ["xStart": xStart.value, "xEnd": xEnd.value, "y": y.value])
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { mark.chartNodes(in: place) }
    }

    /// A point at `x` and `y`; along one axis only, in the plot's middle the other way.
    public struct PointMark: ChartContent {
        let mark: WrittenMark

        public init(x: PlottableValue? = nil, y: PlottableValue? = nil) {
            mark = WrittenMark("PointMark", "PointMark(x:y:)", ["x": x?.value, "y": y?.value])
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { mark.chartNodes(in: place) }
    }

    /// A line across the plot at `y` or up it at `x`; from `yStart` to `yEnd` at `x`; from `xStart` to `xEnd` at `y`.
    public struct RuleMark: ChartContent {
        let mark: WrittenMark

        public init(x: PlottableValue) { mark = WrittenMark("RuleMark", "RuleMark(x:)", ["x": x.value]) }
        public init(y: PlottableValue) { mark = WrittenMark("RuleMark", "RuleMark(y:)", ["y": y.value]) }

        public init(x: PlottableValue? = nil, yStart: PlottableValue, yEnd: PlottableValue) {
            mark = WrittenMark("RuleMark", "RuleMark(x:yStart:yEnd:)", ["x": x?.value, "yStart": yStart.value, "yEnd": yEnd.value])
        }

        public init(xStart: PlottableValue, xEnd: PlottableValue, y: PlottableValue? = nil) {
            mark = WrittenMark("RuleMark", "RuleMark(xStart:xEnd:y:)", ["xStart": xStart.value, "xEnd": xEnd.value, "y": y?.value])
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { mark.chartNodes(in: place) }
    }

    /// A rectangle: at `x` and `y`, `width` and `height` big; between the ends written; the plot's whole width or height
    /// the way none are.
    public struct RectangleMark: ChartContent {
        let mark: WrittenMark

        public init(
            x: PlottableValue? = nil,
            y: PlottableValue? = nil,
            width: MarkDimension = .automatic,
            height: MarkDimension = .automatic
        ) {
            mark = WrittenMark(
                "RectangleMark",
                "RectangleMark(x:y:width:height:)",
                ["x": x?.value, "y": y?.value, "width": width.value, "height": height.value]
            )
        }

        public init(
            xStart: PlottableValue? = nil,
            xEnd: PlottableValue? = nil,
            yStart: PlottableValue? = nil,
            yEnd: PlottableValue? = nil
        ) {
            mark = WrittenMark(
                "RectangleMark",
                "RectangleMark(xStart:xEnd:yStart:yEnd:)",
                ["xStart": xStart?.value, "xEnd": xEnd?.value, "yStart": yStart?.value, "yEnd": yEnd?.value]
            )
        }

        public init(xStart: PlottableValue, xEnd: PlottableValue, y: PlottableValue, height: MarkDimension = .automatic) {
            mark = WrittenMark(
                "RectangleMark",
                "RectangleMark(xStart:xEnd:y:height:)",
                ["xStart": xStart.value, "xEnd": xEnd.value, "y": y.value, "height": height.value]
            )
        }

        public init(x: PlottableValue, yStart: PlottableValue, yEnd: PlottableValue, width: MarkDimension = .automatic) {
            mark = WrittenMark(
                "RectangleMark",
                "RectangleMark(x:yStart:yEnd:width:)",
                ["x": x.value, "yStart": yStart.value, "yEnd": yEnd.value, "width": width.value]
            )
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { mark.chartNodes(in: place) }
    }

    /// A slice of a pie or a ring, its angle its value's share of all of them.
    public struct SectorMark: ChartContent {
        let mark: WrittenMark

        public init(
            angle: PlottableValue,
            innerRadius: MarkDimension = .automatic,
            outerRadius: MarkDimension = .automatic,
            angularInset: CGFloat? = nil
        ) {
            mark = WrittenMark(
                "SectorMark",
                "SectorMark(angle:innerRadius:outerRadius:angularInset:)",
                [
                    "angle": angle.value, "innerRadius": innerRadius.value, "outerRadius": outerRadius.value,
                    "angularInset": angularInset.map { .number($0) },
                ]
            )
        }

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { mark.chartNodes(in: place) }
    }
#endif
