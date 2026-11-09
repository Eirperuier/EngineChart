#if canImport(SwiftUI)
    public import SwiftUI
    #if canImport(UIKit) && !os(watchOS)
        public import UIKit
    #endif

    /// A chart, written as Swift Charts writes one and drawn by the engine: `Chart { … }` of marks, or `Chart(days) { day
    /// in … }` of marks for each element; the chart's modifiers after it (`.chartXAxis { … }`, `.chartXSelection(…)`).
    public struct Chart: View {
        let content: [ChartNode]

        public init(@ChartContentBuilder content: () -> some ChartContent) {
            self.content = content().chartNodes(in: ChartPlace())
        }

        /// Marks for each of `data`'s elements, told apart by their ids.
        public init<Data: RandomAccessCollection>(
            _ data: Data,
            @ChartContentBuilder content: @escaping (Data.Element) -> some ChartContent
        ) where Data.Element: Identifiable {
            self.content = ChartForEach(data: data, id: \.id) { content($0) }.chartNodes(in: ChartPlace())
        }

        /// Marks for each of `data`'s elements, told apart by `id`.
        public init<Data: RandomAccessCollection, ID: Hashable>(
            _ data: Data,
            id: KeyPath<Data.Element, ID>,
            @ChartContentBuilder content: @escaping (Data.Element) -> some ChartContent
        ) {
            self.content = ChartForEach(data: data, id: id) { content($0) }.chartNodes(in: ChartPlace())
        }

        /// A chart of what's already written as the engine's writing.
        public init(nodes: [ChartNode]) { content = nodes }

        public var body: some View { ChartView(content: content) }
    }

    /// A chart's modifier on whatever holds the chart, as Swift Charts' are: it reaches the chart through the views.
    struct ChartModified: View {
        var view: AnyView
        var modifier: ChartModifier

        var body: some View {
            if let apply = ChartTables.chartViewModifiers[modifier.name] { apply(view, modifier) } else { view }
        }
    }

    extension View {
        func chartModifier(_ name: String, _ arguments: [String: ChartValue?] = [:]) -> some View {
            ChartModified(view: AnyView(self), modifier: ChartModifier(name: name, arguments: arguments.compactMapValues { $0 }))
        }

        func chartModifier(_ modifier: ChartModifier) -> some View {
            ChartModified(view: AnyView(self), modifier: modifier)
        }
    }

    /// A scale's domain left to the chart: its values, with 0 or without (`.automatic(includesZero: false)`).
    public struct AutomaticScaleDomain: Sendable {
        let includesZero: Bool
        public static func automatic(includesZero: Bool = true) -> Self { Self(includesZero: includesZero) }
        var value: ChartValue { .member("ScaleDomain", "automatic", ["includesZero": .bool(includesZero)]) }
    }

    // MARK: Scales

    extension View {
        public func chartXScale(domain: ClosedRange<Double>, range: PositionScaleRange? = nil, type: ScaleType? = nil)
            -> some View
        {
            chartModifier("chartXScale", Self.scale(.array([.number(domain.lowerBound), .number(domain.upperBound)]), range, type))
        }

        public func chartXScale(domain: ClosedRange<Date>, range: PositionScaleRange? = nil, type: ScaleType? = nil)
            -> some View
        {
            chartModifier("chartXScale", Self.scale(.array([.date(domain.lowerBound), .date(domain.upperBound)]), range, type))
        }

        /// Names along x in this order.
        public func chartXScale(domain: [String], range: PositionScaleRange? = nil) -> some View {
            chartModifier("chartXScale", Self.scale(.array(domain.map(ChartValue.string)), range, nil))
        }

        public func chartXScale(domain: AutomaticScaleDomain, range: PositionScaleRange? = nil, type: ScaleType? = nil)
            -> some View
        {
            chartModifier("chartXScale", Self.scale(domain.value, range, type))
        }

        public func chartXScale(range: PositionScaleRange? = nil, type: ScaleType? = nil) -> some View {
            chartModifier("chartXScale", Self.scale(nil, range, type))
        }

        public func chartYScale(domain: ClosedRange<Double>, range: PositionScaleRange? = nil, type: ScaleType? = nil)
            -> some View
        {
            chartModifier("chartYScale", Self.scale(.array([.number(domain.lowerBound), .number(domain.upperBound)]), range, type))
        }

        /// Names down y in this order.
        public func chartYScale(domain: [String], range: PositionScaleRange? = nil) -> some View {
            chartModifier("chartYScale", Self.scale(.array(domain.map(ChartValue.string)), range, nil))
        }

        public func chartYScale(domain: AutomaticScaleDomain, range: PositionScaleRange? = nil, type: ScaleType? = nil)
            -> some View
        {
            chartModifier("chartYScale", Self.scale(domain.value, range, type))
        }

        public func chartYScale(range: PositionScaleRange? = nil, type: ScaleType? = nil) -> some View {
            chartModifier("chartYScale", Self.scale(nil, range, type))
        }

        private static func scale(_ domain: ChartValue?, _ range: PositionScaleRange?, _ type: ScaleType?)
            -> [String: ChartValue?]
        {
            ["domain": domain, "range": range?.value, "type": type?.value]
        }

        /// Each series' color, by its name, in this order.
        public func chartForegroundStyleScale(_ pairs: KeyValuePairs<String, Color>) -> some View {
            chartModifier(
                "chartForegroundStyleScale",
                [
                    "domain": .array(pairs.map { .string($0.key) }),
                    "range": .array(pairs.map { .color($0.value) }),
                ]
            )
        }

        public func chartForegroundStyleScale(domain: [String], range: [Color]) -> some View {
            chartModifier(
                "chartForegroundStyleScale",
                ["domain": .array(domain.map(ChartValue.string)), "range": .array(range.map(ChartValue.color))]
            )
        }

        /// Colors in turn for the series, in the order they come.
        public func chartForegroundStyleScale(range: [Color]) -> some View {
            chartModifier("chartForegroundStyleScale", ["range": .array(range.map(ChartValue.color))])
        }

        /// Each series' color worked out from its name.
        public func chartForegroundStyleScale(mapping: @escaping (String) -> Color) -> some View {
            let key = ChartKeys.next()
            nonisolated(unsafe) let mapping = mapping
            let function = ChartCallable(key: key) { arguments in
                .color(MainActor.assumeIsolated { mapping(arguments.first?.string ?? "") })
            }
            return chartModifier(
                ChartModifier(
                    name: "chartForegroundStyleScale",
                    layoutContent: ["mapping": ChartLayoutContent(key: key) { _ in [] }],
                    functions: ["mapping": function]
                )
            )
        }
    }

    // MARK: Scales of shapes, strokes and sizes

    extension View {
        /// Each series' point shape, by its name, in this order.
        public func chartSymbolScale(_ pairs: KeyValuePairs<String, ChartSymbolShape>) -> some View {
            chartModifier(
                "chartSymbolScale",
                ["domain": .array(pairs.map { .string($0.key) }), "range": .array(pairs.map { $0.value.value })]
            )
        }

        public func chartSymbolScale(domain: [String], range: [ChartSymbolShape]) -> some View {
            chartModifier(
                "chartSymbolScale",
                ["domain": .array(domain.map(ChartValue.string)), "range": .array(range.map(\.value))]
            )
        }

        /// Shapes in turn for the series, in the order they come.
        public func chartSymbolScale(range: [ChartSymbolShape]) -> some View {
            chartModifier("chartSymbolScale", ["range": .array(range.map(\.value))])
        }

        /// Each series' stroke, by its name, in this order.
        public func chartLineStyleScale(domain: [String], range: [StrokeStyle]) -> some View {
            chartModifier(
                "chartLineStyleScale",
                ["domain": .array(domain.map(ChartValue.string)), "range": .array(range.map(ChartValue.stroke))]
            )
        }

        public func chartLineStyleScale(range: [StrokeStyle]) -> some View {
            chartModifier("chartLineStyleScale", ["range": .array(range.map(ChartValue.stroke))])
        }

        /// Each series' point area, by its name, in this order.
        public func chartSymbolSizeScale(domain: [String], range: [CGFloat]) -> some View {
            chartModifier(
                "chartSymbolSizeScale",
                ["domain": .array(domain.map(ChartValue.string)), "range": .array(range.map { .number($0) })]
            )
        }

        public func chartSymbolSizeScale(range: [CGFloat]) -> some View {
            chartModifier("chartSymbolSizeScale", ["range": .array(range.map { .number($0) })])
        }
    }

    // MARK: Axes and legend

    extension View {
        public func chartXAxis(_ visibility: Visibility) -> some View {
            chartModifier("chartXAxis", ["visibility": .visibility(visibility)])
        }

        public func chartXAxis(@AxisContentBuilder content: () -> some AxisContent) -> some View {
            chartModifier(ChartModifier(name: "chartXAxis", content: ["content": content().axisNodes(in: ChartPlace().at(0))]))
        }

        public func chartYAxis(_ visibility: Visibility) -> some View {
            chartModifier("chartYAxis", ["visibility": .visibility(visibility)])
        }

        public func chartYAxis(@AxisContentBuilder content: () -> some AxisContent) -> some View {
            chartModifier(ChartModifier(name: "chartYAxis", content: ["content": content().axisNodes(in: ChartPlace().at(1))]))
        }

        public func chartXAxisLabel(
            _ label: String,
            position: AnnotationPosition = .automatic,
            alignment: Alignment? = nil,
            spacing: CGFloat? = nil
        ) -> some View {
            chartModifier("chartXAxisLabel", Self.title(label, position, alignment, spacing))
        }

        public func chartYAxisLabel(
            _ label: String,
            position: AnnotationPosition = .automatic,
            alignment: Alignment? = nil,
            spacing: CGFloat? = nil
        ) -> some View {
            chartModifier("chartYAxisLabel", Self.title(label, position, alignment, spacing))
        }

        private static func title(_ label: String, _ position: AnnotationPosition, _ alignment: Alignment?, _ spacing: CGFloat?)
            -> [String: ChartValue?]
        {
            [
                "label": .string(label), "position": position == .automatic ? nil : position.value,
                "alignment": alignment.map(ChartValue.alignment), "spacing": spacing.map { .number($0) },
            ]
        }

        public func chartLegend(_ visibility: Visibility) -> some View {
            chartModifier("chartLegend", ["visibility": .visibility(visibility)])
        }

        public func chartLegend(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil)
            -> some View
        {
            chartModifier(
                "chartLegend",
                [
                    "position": position.value, "alignment": alignment.map(ChartValue.alignment),
                    "spacing": spacing.map { .number($0) },
                ]
            )
        }

        /// The plot styled: `chartPlotStyle { plot in plot.frame(height: 200).background(.gray.opacity(0.1)) }`.
        public func chartPlotStyle(_ content: (ChartPlotContent) -> ChartPlotContent) -> some View {
            let plot = content(ChartPlotContent())
            let apply = plot.apply
            var node = ChartNode(id: ChartNodeID(written: "chartPlotStyle"), component: "EmptyView", modifiers: plot.modifiers)
            node.restyle = ChartRestyle(key: ChartKeys.next(), apply: apply)
            return chartModifier(ChartModifier(name: "chartPlotStyle", content: ["content": [node]]))
        }
    }

    /// The plot as `chartPlotStyle` styles it: as high as `frame(height:)` says, its background behind the marks.
    public struct ChartPlotContent {
        var modifiers: [ChartModifier] = []
        var apply: (AnyView) -> AnyView = { $0 }

        private func with(_ modifier: ChartModifier, _ done: @escaping (AnyView) -> AnyView) -> Self {
            var plot = self
            plot.modifiers.append(modifier)
            let before = apply
            plot.apply = { done(before($0)) }
            return plot
        }

        public func frame(width: CGFloat? = nil, height: CGFloat? = nil) -> Self {
            with(
                ChartModifier(
                    name: "frame",
                    arguments: ["width": width.map { .number($0) }, "height": height.map { .number($0) }].compactMapValues { $0 }
                )
            ) { AnyView($0.frame(width: width, height: height)) }
        }

        public func background(_ color: Color) -> Self {
            with(ChartModifier(name: "background", arguments: ["style": .color(color)])) { AnyView($0.background(color)) }
        }

        public func border(_ color: Color, width: CGFloat = 1) -> Self {
            with(ChartModifier(name: "border", arguments: ["content": .color(color), "width": .number(width)])) {
                AnyView($0.border(color, width: width))
            }
        }
    }

    // MARK: Selection and scrolling

    extension View {
        /// The date under a held finger, nil once it's let go.
        public func chartXSelection(value: Binding<Date?>) -> some View {
            chartModifier("chartXSelection", ["value": Self.binding(value, kind: "date", ChartValue.date) { $0.date }])
        }

        /// The number under a held finger, nil once it's let go.
        public func chartXSelection(value: Binding<Double?>) -> some View {
            chartModifier("chartXSelection", ["value": Self.binding(value, kind: "number", ChartValue.number) { $0.number }])
        }

        /// The name under a held finger, nil once it's let go.
        public func chartXSelection(value: Binding<String?>) -> some View {
            chartModifier("chartXSelection", ["value": Self.binding(value, kind: "string", ChartValue.string) { $0.string }])
        }

        /// The dates a drag runs over, nil once it's let go.
        public func chartXSelection(range: Binding<ClosedRange<Date>?>) -> some View {
            chartModifier("chartXSelection", ["range": Self.range(range, ChartValue.date) { $0.date }])
        }

        /// The numbers a drag runs over along x, nil once it's let go.
        public func chartXSelection(range: Binding<ClosedRange<Double>?>) -> some View {
            chartModifier("chartXSelection", ["range": Self.range(range, ChartValue.number) { $0.number }])
        }

        /// The numbers a drag runs over up y, nil once it's let go.
        public func chartYSelection(range: Binding<ClosedRange<Double>?>) -> some View {
            chartModifier("chartYSelection", ["range": Self.range(range, ChartValue.number) { $0.number }])
        }

        /// A range the chart reads and writes, as the engine holds it: `{lowerBound, upperBound}`.
        private static func range<Bound: Comparable>(
            _ binding: Binding<ClosedRange<Bound>?>,
            _ written: @escaping (Bound) -> ChartValue,
            read: @escaping (ChartValue) -> Bound?
        ) -> ChartValue {
            .binding(
                ChartBinding(
                    key: AnyHashable("range \(String(describing: binding.wrappedValue))"),
                    kind: "data",
                    Binding(
                        get: {
                            binding.wrappedValue.map {
                                .object(["lowerBound": written($0.lowerBound), "upperBound": written($0.upperBound)])
                            } ?? .null
                        },
                        set: { value in
                            guard let low = value["lowerBound"].flatMap(read), let high = value["upperBound"].flatMap(read),
                                low <= high
                            else {
                                binding.wrappedValue = nil
                                return
                            }
                            binding.wrappedValue = low...high
                        }
                    )
                )
            )
        }

        public func chartYSelection(value: Binding<Double?>) -> some View {
            chartModifier("chartYSelection", ["value": Self.binding(value, kind: "number", ChartValue.number) { $0.number }])
        }

        public func chartScrollableAxes(_ axes: Axis.Set) -> some View {
            chartModifier("chartScrollableAxes", ["axes": .axes(axes)])
        }

        /// How much of x shows at once: seconds along dates.
        public func chartXVisibleDomain(length: Double) -> some View {
            chartModifier("chartXVisibleDomain", ["length": .number(length)])
        }

        public func chartYVisibleDomain(length: Double) -> some View {
            chartModifier("chartYVisibleDomain", ["length": .number(length)])
        }

        /// Kept at the date x is scrolled to, and moved to it where it changes.
        public func chartScrollPosition(x: Binding<Date>) -> some View {
            let binding = Binding<Date?>(get: { x.wrappedValue }, set: { if let date = $0 { x.wrappedValue = date } })
            return chartModifier("chartScrollPosition", ["x": Self.binding(binding, kind: "date", ChartValue.date) { $0.date }])
        }

        public func chartScrollPosition(x: Binding<Double>) -> some View {
            let binding = Binding<Double?>(get: { x.wrappedValue }, set: { if let number = $0 { x.wrappedValue = number } })
            return chartModifier(
                "chartScrollPosition",
                ["x": Self.binding(binding, kind: "number", ChartValue.number) { $0.number }]
            )
        }

        public func chartScrollPosition(initialX: Date) -> some View {
            chartModifier("chartScrollPosition", ["initialX": .date(initialX)])
        }

        public func chartScrollPosition(initialX: Double) -> some View {
            chartModifier("chartScrollPosition", ["initialX": .number(initialX)])
        }

        public func chartScrollTargetBehavior(_ behavior: ChartScrollTargetBehavior) -> some View {
            chartModifier("chartScrollTargetBehavior", ["behavior": behavior.value])
        }

        /// A value the chart reads and writes, as the engine holds it.
        private static func binding<Value: Equatable>(
            _ binding: Binding<Value?>,
            kind: String,
            _ written: @escaping (Value) -> ChartValue,
            read: @escaping (ChartValue) -> Value?
        ) -> ChartValue {
            .binding(
                ChartBinding(
                    key: AnyHashable("\(kind) \(String(describing: binding.wrappedValue))"),
                    kind: kind,
                    Binding(get: { binding.wrappedValue.map(written) ?? .null }, set: { binding.wrappedValue = read($0) })
                )
            )
        }
    }

    // MARK: Over and behind the plot

    /// The chart as views over or behind it see it (Swift Charts' `ChartProxy`): the plot's size and frame, and where a
    /// value stands along each axis.
    public struct ChartProxy {
        let value: ChartValue

        public var plotSize: CGSize {
            CGSize(width: value["plotSize"]?["width"]?.number ?? 0, height: value["plotSize"]?["height"]?.number ?? 0)
        }

        public var plotFrame: CGRect {
            guard case .symbol(let frame)? = value["plotFrame"] else { return .zero }
            let number = { (name: String) in frame.arguments[name]?.number ?? 0 }
            return CGRect(x: number("x"), y: number("y"), width: number("width"), height: number("height"))
        }

        /// Where along the plot a number on x stands, from its leading edge.
        public func position(forX x: Double) -> CGFloat? { position(x, along: value["x"]) }
        public func position(forX date: Date) -> CGFloat? { position(date.timeIntervalSince1970, along: value["x"], dates: true) }
        /// Where down the plot a number on y stands, from its top.
        public func position(forY y: Double) -> CGFloat? { position(y, along: value["y"]) }

        public func value(atX position: CGFloat) -> Double? { at(position, along: value["x"]) }
        public func date(atX position: CGFloat) -> Date? {
            at(position, along: value["x"], dates: true).map(Date.init(timeIntervalSince1970:))
        }
        public func value(atY position: CGFloat) -> Double? { at(position, along: value["y"]) }

        private func ends(_ scale: ChartValue?, dates: Bool) -> (start: Double, end: Double, length: Double)? {
            guard let scale, let length = scale["length"]?.number, length > 0 else { return nil }
            let start = (dates ? scale["startDate"] : nil)?.number ?? scale["start"]?.number
            let end = (dates ? scale["endDate"] : nil)?.number ?? scale["end"]?.number
            guard let start, let end, end != start else { return nil }
            return (start, end, length)
        }

        private func position(_ value: Double, along scale: ChartValue?, dates: Bool = false) -> CGFloat? {
            ends(scale, dates: dates).map { ($0.length * (value - $0.start) / ($0.end - $0.start)) }
        }

        private func at(_ position: CGFloat, along scale: ChartValue?, dates: Bool = false) -> Double? {
            ends(scale, dates: dates).map { $0.start + ($0.end - $0.start) * position / $0.length }
        }
    }

    extension View {
        /// Views over the chart, given its proxy.
        public func chartOverlay(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> some View)
            -> some View
        {
            chartModifier(Self.layer("chartOverlay", alignment, content))
        }

        /// Views behind the chart, given its proxy.
        public func chartBackground(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> some View)
            -> some View
        {
            chartModifier(Self.layer("chartBackground", alignment, content))
        }

        /// A gesture over the plot, given the chart's proxy: its locations the plot's, as `proxy.value(atX:)` reads them.
        public func chartGesture(_ gesture: @escaping (ChartProxy) -> some Gesture) -> some View {
            let views = ChartViews(key: ChartKeys.next()) { proxy in
                AnyView(Color.clear.contentShape(Rectangle()).gesture(gesture(ChartProxy(value: proxy ?? .null))))
            }
            return chartModifier(
                ChartModifier(name: "chartGesture", arguments: ["alignment": .alignment(.topLeading)], views: ["content": views])
            )
        }

        private static func layer(_ name: String, _ alignment: Alignment, _ content: @escaping (ChartProxy) -> some View)
            -> ChartModifier
        {
            let views = ChartViews(key: ChartKeys.next()) { proxy in AnyView(content(ChartProxy(value: proxy ?? .null))) }
            return ChartModifier(name: name, arguments: ["alignment": .alignment(alignment)], views: ["content": views])
        }
    }

    #if canImport(UIKit) && !os(watchOS)
        /// A chart in UIKit: `ChartUIView(Chart { … }.chartXAxis { … })`. Its marks and axes are drawn by the engine's own
        /// layers; what the chart holds as views (annotations, a legend, titles) is SwiftUI's, hosted in it.
        public final class ChartUIView: UIView {
            private let host: UIHostingController<AnyView>

            public init(_ chart: some View) {
                host = UIHostingController(rootView: AnyView(chart))
                super.init(frame: .zero)
                host.view.backgroundColor = .clear
                host.view.translatesAutoresizingMaskIntoConstraints = false
                addSubview(host.view)
                NSLayoutConstraint.activate([
                    host.view.leadingAnchor.constraint(equalTo: leadingAnchor),
                    host.view.trailingAnchor.constraint(equalTo: trailingAnchor),
                    host.view.topAnchor.constraint(equalTo: topAnchor),
                    host.view.bottomAnchor.constraint(equalTo: bottomAnchor),
                ])
            }

            @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

            /// The chart shown, changed: drawn again as SwiftUI updates a chart, its scale moving as it does.
            public func update(_ chart: some View) {
                host.rootView = AnyView(chart)
            }

            public override func didMoveToWindow() {
                super.didMoveToWindow()
                // The hosting controller's view is a view of this one's: its controller a child of this one's, where
                // there is one, so it's told of appearing and trait changes.
                if window != nil, host.parent == nil, let parent = owner {
                    parent.addChild(host)
                    host.didMove(toParent: parent)
                }
            }

            private var owner: UIViewController? {
                var responder: UIResponder? = next
                while let current = responder {
                    if let controller = current as? UIViewController { return controller }
                    responder = current.next
                }
                return nil
            }

            public override func sizeThatFits(_ size: CGSize) -> CGSize { host.sizeThatFits(in: size) }
            public override var intrinsicContentSize: CGSize { host.view.intrinsicContentSize }
        }
    #endif
#endif
