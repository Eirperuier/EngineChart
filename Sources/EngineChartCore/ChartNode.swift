#if canImport(SwiftUI)
    public import SwiftUI

    /// A chart as written, the way Swift Charts writes it: a mark (`BarMark`), an axis's mark (`AxisGridLine`), a piece
    /// of an axis's label (`Text`), each with its arguments by name, what it holds (a `mask`'s marks, an `AxisMarks`'
    /// marks), and its modifiers in the order written. What the engine draws from (`EngineChartView`), and what Swift
    /// Charts draws from where it's asked to (`ChartView`'s Swift Charts path).
    /// Values are Swift's (`ChartValue`): a style a `Color` or an `AnyShapeStyle`, a stroke a `StrokeStyle`; how a
    /// language writes them is its own to read (the cards' renderer, CardUI, reads the card language's).
    public struct ChartNode: Hashable, Identifiable, @unchecked Sendable {
        public var id: ChartNodeID
        public var component: String
        /// Which of its forms it was written in (an initializer's labels), where it has more than one.
        public var form: String
        public var arguments: [String: ChartValue]
        /// What it holds, by the parameter that holds it: an `AxisMarks`' marks, a `ForEach`'s.
        public var content: [String: [ChartNode]]
        /// What it holds worked out for each of an axis's values (`AxisMarks { value in … }`).
        public var layoutContent: [String: ChartLayoutContent]
        /// Views it holds (an annotation's, `.symbol { … }`'s, `chartOverlay`'s), drawn as they are.
        public var views: [String: ChartViews]
        /// Functions it's given (a function plot's `{ x in sin(x) }`), run where it's drawn.
        public var functions: [String: ChartCallable]
        public var modifiers: [ChartModifier]
        /// Its modifiers done to a view, as written: `chartPlotStyle { plot in plot.background(.gray) }`'s, done to the
        /// plot.
        public var restyle: ChartRestyle?

        public init(
            id: ChartNodeID,
            component: String,
            form: String = "",
            arguments: [String: ChartValue] = [:],
            content: [String: [ChartNode]] = [:],
            layoutContent: [String: ChartLayoutContent] = [:],
            views: [String: ChartViews] = [:],
            functions: [String: ChartCallable] = [:],
            modifiers: [ChartModifier] = []
        ) {
            (self.id, self.component, self.form, self.arguments, self.content) = (id, component, form, arguments, content)
            (self.layoutContent, self.views, self.functions, self.modifiers) = (layoutContent, views, functions, modifiers)
        }

        /// The modifier a vectorized plot's marks carry (`LinePlot(…)`, `BarPlot(…)`): each of its points a mark, drawn
        /// as the plot draws them.
        public static let plotted = "·plotted"
    }

    /// A modifier as written: its name, its arguments by name, and what it holds (a `mask`'s marks, an annotation's
    /// views).
    public struct ChartModifier: Hashable, @unchecked Sendable {
        public var name: String
        public var form: String
        public var arguments: [String: ChartValue]
        public var content: [String: [ChartNode]]
        public var layoutContent: [String: ChartLayoutContent]
        public var views: [String: ChartViews]
        /// A scale's mapping (`chartSymbolScale { name in … }`), run for a value where the chart asks.
        public var functions: [String: ChartCallable]

        public init(
            name: String,
            form: String = "",
            arguments: [String: ChartValue] = [:],
            content: [String: [ChartNode]] = [:],
            layoutContent: [String: ChartLayoutContent] = [:],
            views: [String: ChartViews] = [:],
            functions: [String: ChartCallable] = [:]
        ) {
            (self.name, self.form, self.arguments, self.content, self.layoutContent, self.views) = (
                name, form, arguments, content, layoutContent, views
            )
            self.functions = functions
        }
    }

    /// Which mark a node is: the one written (`written`, the same for every element a `ForEach` makes of it) and, made
    /// by `ForEach`es, the elements it's made for, the outermost first.
    public struct ChartNodeID: Hashable, @unchecked Sendable {
        public var written: AnyHashable
        public var elements: [ChartValue]

        public init(written: AnyHashable, elements: [ChartValue] = []) { (self.written, self.elements) = (written, elements) }
        /// Which mark was written, as `RenderID.node`.
        public var node: AnyHashable { written }
    }

    /// What an `AxisMarks { value in … }` holds at one of its values: its marks there.
    public struct ChartLayoutContent: Hashable, @unchecked Sendable {
        /// The marks at a value, given the value (`AxisValue`: the value, its index among the axis's values, their
        /// count).
        public var marks: (ChartAxisValue) -> [ChartNode]
        /// What tells one closure from another: the same key, the same marks for the same value.
        public var key: AnyHashable

        public init(key: AnyHashable, marks: @escaping (ChartAxisValue) -> [ChartNode]) {
            (self.key, self.marks) = (key, marks)
        }

        public static func == (one: Self, other: Self) -> Bool { one.key == other.key }
        public func hash(into hasher: inout Hasher) { hasher.combine(key) }
    }

    /// A value on an axis, as `AxisMarks { value in … }` sees it (Swift Charts' `AxisValue`).
    public struct ChartAxisValue: Hashable, Sendable {
        public var value: ChartValue
        public var index: Int
        public var count: Int

        public init(value: ChartValue, index: Int, count: Int) {
            (self.value, self.index, self.count) = (value, index, count)
        }
    }

    /// Views a mark or a chart holds, made where they're drawn: an annotation's (`.annotation { … }`), a symbol's
    /// (`.symbol { … }`), what's over or behind the plot (`chartOverlay { proxy in … }`, given the chart's proxy).
    public struct ChartViews: Hashable, @unchecked Sendable {
        public var make: (ChartProxyValue?) -> AnyView
        /// What tells one from another: the same key, the same views.
        public var key: AnyHashable
        /// How many views it makes, where that's known (none: nothing to draw).
        public var count: Int

        public init(key: AnyHashable, count: Int = 1, make: @escaping (ChartProxyValue?) -> AnyView) {
            (self.key, self.count, self.make) = (key, count, make)
        }

        public static func == (one: Self, other: Self) -> Bool { one.key == other.key }
        public func hash(into hasher: inout Hasher) { hasher.combine(key) }
    }

    /// A function written in the chart (`{ x in sin(x) }`, `{ name in … }`), run with its arguments.
    public struct ChartCallable: Hashable, @unchecked Sendable {
        public var call: @Sendable ([ChartValue]) -> ChartValue
        /// What tells one from another: the same key, the same results.
        public var key: AnyHashable

        public init(key: AnyHashable, call: @escaping @Sendable ([ChartValue]) -> ChartValue) {
            (self.key, self.call) = (key, call)
        }
        public static func == (one: Self, other: Self) -> Bool { one.key == other.key }
        public func hash(into hasher: inout Hasher) { hasher.combine(key) }
    }

    /// What a modifier does to a view as written (`chartPlotStyle { plot in plot.background(.gray) }`), done to `view`.
    public struct ChartRestyle: Hashable, @unchecked Sendable {
        public var apply: (AnyView) -> AnyView
        public var key: AnyHashable

        public init(key: AnyHashable, apply: @escaping (AnyView) -> AnyView) { (self.key, self.apply) = (key, apply) }
        public static func == (one: Self, other: Self) -> Bool { one.key == other.key }
        public func hash(into hasher: inout Hasher) { hasher.combine(key) }
    }

    /// What a chart's proxy gives views over the plot (`chartOverlay { proxy in … }`), as a value.
    public typealias ChartProxyValue = ChartValue

    /// A value as written in a chart: a number, words, a date, a list, fields, or a member of one of Swift's and
    /// Swift Charts' types (`.value("Day", d, unit: .day)`, `.ratio(0.5)`, `.round`, `Color.blue`), kept by name with
    /// what it was written with.
    public indirect enum ChartValue: Hashable, @unchecked Sendable {
        case null
        case bool(Bool)
        case number(Double)
        case string(String)
        case date(Date)
        case array([ChartValue])
        case object([String: ChartValue])
        case symbol(ChartSymbol)
        /// What a chart writes back to (`chartXSelection(value: $picked)`, `chartScrollPosition(x: $start)`).
        case binding(ChartBinding)

        public subscript(key: String) -> ChartValue? {
            guard case .object(let object) = self else { return nil }
            return object[key]
        }

        /// As a number: a number, a true 1 and a false 0, words that are a number.
        public var number: Double? {
            switch self {
            case .number(let number): number
            case .bool(let bool): bool ? 1 : 0
            case .string(let string): Double(string.trimmingCharacters(in: .whitespacesAndNewlines))
            default: nil
            }
        }

        public var string: String? { if case .string(let string) = self { string } else { nil } }
        public var date: Date? { if case .date(let date) = self { date } else { nil } }

        /// Whether it reads as true: a true, a number but 0, words but none or "false", a list with something in it, a
        /// date, fields, a member.
        public var isTruthy: Bool {
            switch self {
            case .null: false
            case .bool(let bool): bool
            case .number(let number): number != 0
            case .string(let string): !string.isEmpty && string != "false"
            case .array(let items): !items.isEmpty
            case .object, .date, .symbol, .binding: true
            }
        }

        public var isNull: Bool { self == .null }

        /// How words are read as a date where a chart plots dates (`.value("Day", "2026-11-09")`), as the language that
        /// wrote the chart reads them; none by default.
        nonisolated(unsafe) public static var readsDate: (String) -> Date? = { _ in nil }
    }

    /// A member of one of Swift's or Swift Charts' types as written: its type, its name (a static member, an
    /// initializer, a method), and its arguments by name (a method's receiver under `self`); and what it makes where
    /// it's a color, a style, a stroke, a font, a format or a shape (`made`), as the language that wrote it makes it.
    public struct ChartSymbol: Hashable, @unchecked Sendable {
        public var type: String
        public var name: String
        public var arguments: [String: ChartValue]
        /// What it makes, worked out where it's asked for; not part of what it is (two written alike make alike).
        public var made: ChartMade?

        public init(type: String = "", name: String, arguments: [String: ChartValue] = [:], made: ChartMade? = nil) {
            (self.type, self.name, self.arguments, self.made) = (type, name, arguments, made)
        }

        public static func == (one: Self, other: Self) -> Bool {
            one.type == other.type && one.name == other.name && one.arguments == other.arguments
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(type)
            hasher.combine(name)
            hasher.combine(arguments)
        }
    }

    /// What a written member makes, each worked out once where it's first asked for: as a color, a shape style, a
    /// stroke, a font, a date format, a shape; nil where it isn't one.
    public final class ChartMade: @unchecked Sendable {
        public lazy var color: Color? = makeColor()
        public lazy var style: AnyShapeStyle? = makeStyle()
        public lazy var stroke: StrokeStyle? = makeStroke()
        public lazy var font: Font? = makeFont()
        public lazy var dateFormat: Date.FormatStyle? = makeDateFormat()
        public lazy var shape: AnyShape? = makeShape()
        private let makeColor: () -> Color?
        private let makeStyle: () -> AnyShapeStyle?
        private let makeStroke: () -> StrokeStyle?
        private let makeFont: () -> Font?
        private let makeDateFormat: () -> Date.FormatStyle?
        private let makeShape: () -> AnyShape?

        public init(
            color: @escaping () -> Color? = { nil },
            style: @escaping () -> AnyShapeStyle? = { nil },
            stroke: @escaping () -> StrokeStyle? = { nil },
            font: @escaping () -> Font? = { nil },
            dateFormat: @escaping () -> Date.FormatStyle? = { nil },
            shape: @escaping () -> AnyShape? = { nil }
        ) {
            (makeColor, makeStyle, makeStroke) = (color, style, stroke)
            (makeFont, makeDateFormat, makeShape) = (font, dateFormat, shape)
        }
    }

    /// A value a chart reads and writes: what it shows picked, where it's scrolled to.
    public struct ChartBinding: Hashable {
        public var binding: Binding<ChartValue>
        /// What it holds: "number", "date" or "string", where that's known; a date where it isn't.
        public var kind: String?
        /// What tells one from another: the same key, the same value written.
        public var key: AnyHashable

        public init(key: AnyHashable, kind: String? = nil, _ binding: Binding<ChartValue>) {
            (self.key, self.kind, self.binding) = (key, kind, binding)
        }
        public static func == (one: Self, other: Self) -> Bool { one.key == other.key }
        public func hash(into hasher: inout Hasher) { hasher.combine(key) }
    }

#endif

#if canImport(SwiftUI)
    /// Views held where a chart draws them (an annotation's, a symbol's, an axis's label), made as written.
    package struct HeldViews: View {
        package var views: ChartViews?
        package var proxy: ChartValue? = nil

        nonisolated package init(views: ChartViews?, proxy: ChartValue? = nil) {
            (self.views, self.proxy) = (views, proxy)
        }

        package var body: some View { views?.make(proxy) ?? AnyView(EmptyView()) }
    }
#endif
