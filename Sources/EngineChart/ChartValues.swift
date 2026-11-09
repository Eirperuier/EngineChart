#if canImport(SwiftUI)
    public import SwiftUI

    // Swift's and Swift Charts' values as the engine reads them (`ChartValue`): members by their type and name, as
    // written, with what they make where it's a color, a style, a stroke, a font, a format or a shape.

    extension ChartValue {
        static func member(_ type: String, _ name: String, _ arguments: [String: ChartValue?] = [:], made: ChartMade? = nil)
            -> ChartValue
        {
            .symbol(ChartSymbol(type: type, name: name, arguments: arguments.compactMapValues { $0 }, made: made))
        }

        static func color(_ color: Color) -> ChartValue {
            .member("Color", "·\(color)", made: ChartMade(color: { color }, style: { AnyShapeStyle(color) }))
        }

        static func stroke(_ style: StrokeStyle) -> ChartValue {
            let cap = ["butt", "round", "square"][Int(style.lineCap.rawValue)]
            let join = ["miter", "round", "bevel"][Int(style.lineJoin.rawValue)]
            return .member(
                "StrokeStyle",
                "StrokeStyle",
                [
                    "lineWidth": .number(style.lineWidth), "lineCap": .member("CGLineCap", cap),
                    "lineJoin": .member("CGLineJoin", join), "miterLimit": .number(style.miterLimit),
                    "dash": .array(style.dash.map { .number($0) }), "dashPhase": .number(style.dashPhase),
                ],
                made: ChartMade(stroke: { style })
            )
        }

        static func font(_ font: Font) -> ChartValue {
            .member("Font", "·\(font)", made: ChartMade(font: { font }))
        }

        static func dateFormat(_ format: Date.FormatStyle) -> ChartValue {
            .member("Date.FormatStyle", "·\(format.hashValue)", made: ChartMade(dateFormat: { format }))
        }

        static func unitPoint(_ point: UnitPoint) -> ChartValue {
            let named: [(UnitPoint, String)] = [
                (.zero, "zero"), (.center, "center"), (.leading, "leading"), (.trailing, "trailing"), (.top, "top"),
                (.bottom, "bottom"), (.topLeading, "topLeading"), (.topTrailing, "topTrailing"),
                (.bottomLeading, "bottomLeading"), (.bottomTrailing, "bottomTrailing"),
            ]
            if let name = named.first(where: { $0.0 == point })?.1 { return .member("UnitPoint", name) }
            return .member("UnitPoint", "UnitPoint", ["x": .number(point.x), "y": .number(point.y)])
        }

        static func alignment(_ alignment: Alignment) -> ChartValue {
            let named: [(Alignment, String)] = [
                (.center, "center"), (.leading, "leading"), (.trailing, "trailing"), (.top, "top"), (.bottom, "bottom"),
                (.topLeading, "topLeading"), (.topTrailing, "topTrailing"), (.bottomLeading, "bottomLeading"),
                (.bottomTrailing, "bottomTrailing"),
            ]
            return .member("Alignment", named.first { $0.0 == alignment }?.1 ?? "center")
        }

        static func unit(_ component: Calendar.Component) -> ChartValue {
            let name: String =
                switch component {
                case .era: "era"
                case .year: "year"
                case .month: "month"
                case .day: "day"
                case .hour: "hour"
                case .minute: "minute"
                case .second: "second"
                case .weekday: "weekday"
                case .weekdayOrdinal: "weekdayOrdinal"
                case .quarter: "quarter"
                case .weekOfMonth: "weekOfMonth"
                case .weekOfYear: "weekOfYear"
                case .yearForWeekOfYear: "yearForWeekOfYear"
                case .nanosecond: "nanosecond"
                default: "day"
                }
            return .member("Calendar.Component", name)
        }

        static func visibility(_ visibility: Visibility) -> ChartValue {
            .member("Visibility", visibility == .hidden ? "hidden" : visibility == .visible ? "visible" : "automatic")
        }

        static func blendMode(_ mode: BlendMode) -> ChartValue {
            let names: [(BlendMode, String)] = [
                (.normal, "normal"), (.multiply, "multiply"), (.screen, "screen"), (.overlay, "overlay"),
                (.darken, "darken"), (.lighten, "lighten"), (.colorDodge, "colorDodge"), (.colorBurn, "colorBurn"),
                (.softLight, "softLight"), (.hardLight, "hardLight"), (.difference, "difference"),
                (.exclusion, "exclusion"), (.hue, "hue"), (.saturation, "saturation"), (.color, "color"),
                (.luminosity, "luminosity"), (.sourceAtop, "sourceAtop"), (.destinationOver, "destinationOver"),
                (.destinationOut, "destinationOut"), (.plusDarker, "plusDarker"), (.plusLighter, "plusLighter"),
            ]
            return .member("BlendMode", names.first { $0.0 == mode }?.1 ?? "normal")
        }

        static func axes(_ axes: Axis.Set) -> ChartValue {
            switch axes {
            case .horizontal: .member("Axis.Set", "horizontal")
            case .vertical: .member("Axis.Set", "vertical")
            default: .array([.member("Axis.Set", "horizontal"), .member("Axis.Set", "vertical")])
            }
        }

        static func components(_ components: DateComponents) -> ChartValue {
            let parts: [(String, Int?)] = [
                ("year", components.year), ("month", components.month), ("day", components.day),
                ("hour", components.hour), ("minute", components.minute), ("second", components.second),
                ("weekday", components.weekday), ("weekOfYear", components.weekOfYear),
            ]
            return .object(
                Dictionary(uniqueKeysWithValues: parts.compactMap { name, value in value.map { (name, .number(Double($0))) } })
            )
        }
    }

    /// A value a mark is plotted at, as Swift Charts writes it: `.value("Day", day, unit: .day)`, `.value("Steps", 4200)`,
    /// `.value("Team", "Red")`.
    public struct PlottableValue: Sendable {
        let value: ChartValue

        private static func value(_ label: String, _ value: ChartValue, unit: Calendar.Component? = nil) -> Self {
            PlottableValue(
                value: .member("PlottableValue", "value", ["label": .string(label), "value": value, "unit": unit.map(ChartValue.unit)])
            )
        }

        public static func value(_ label: String, _ value: some BinaryFloatingPoint) -> Self {
            Self.value(label, .number(Double(value)))
        }

        public static func value(_ label: String, _ value: some BinaryInteger) -> Self {
            Self.value(label, .number(Double(value)))
        }

        /// Words: a category, each a band along its axis.
        public static func value(_ label: String, _ value: String) -> Self { Self.value(label, .string(value)) }

        /// A date; `unit:` a calendar unit's band (a day's bar), as Swift Charts plots it.
        public static func value(_ label: String, _ value: Date, unit: Calendar.Component? = nil) -> Self {
            Self.value(label, .date(value), unit: unit)
        }
    }

    /// How wide or high a mark is: as Swift Charts makes it, points, a share of its band, or its band less some points.
    public enum MarkDimension: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, Sendable {
        case automatic
        case fixed(CGFloat)
        case ratio(CGFloat)
        case inset(CGFloat)

        public init(floatLiteral value: Double) { self = .fixed(value) }
        public init(integerLiteral value: Int) { self = .fixed(CGFloat(value)) }

        var value: ChartValue? {
            switch self {
            case .automatic: nil
            case .fixed(let points): .member("MarkDimension", "fixed", ["fixed": .number(points)])
            case .ratio(let ratio): .member("MarkDimension", "ratio", ["ratio": .number(ratio)])
            case .inset(let inset): .member("MarkDimension", "inset", ["inset": .number(inset)])
            }
        }
    }

    /// How marks at one place stack: on each other (`.standard`), as shares (`.normalized`), centered, or not at all.
    public enum MarkStackingMethod: String {
        case standard, normalized, center, unstacked

        var value: ChartValue? { self == .standard ? nil : .member("MarkStackingMethod", rawValue) }
    }

    /// How a line runs between its points.
    public enum InterpolationMethod: String {
        case linear, catmullRom, cardinal, monotone, stepStart, stepCenter, stepEnd

        var value: ChartValue { .member("InterpolationMethod", rawValue) }
    }

    /// A point's shape, Swift Charts' own, filled or outlined inside its edge (`.circle.strokeBorder(lineWidth: 2)`).
    public struct ChartSymbolShape: Sendable {
        let value: ChartValue

        private static func named(_ name: String) -> Self { Self(value: .member("BasicChartSymbolShape", name)) }
        public static let circle = named("circle")
        public static let square = named("square")
        public static let triangle = named("triangle")
        public static let diamond = named("diamond")
        public static let pentagon = named("pentagon")
        public static let plus = named("plus")
        public static let cross = named("cross")
        public static let asterisk = named("asterisk")

        /// Outlined `lineWidth` points inside its edge, nothing inside.
        public func strokeBorder(lineWidth: CGFloat = 1) -> Self {
            Self(value: .member("BasicChartSymbolShape", "strokeBorder", ["self": value, "lineWidth": .number(lineWidth)]))
        }
    }

    /// Where an annotation stands by its mark.
    public enum AnnotationPosition: String {
        case automatic, top, bottom, leading, trailing, overlay, topLeading, topTrailing, bottomLeading, bottomTrailing

        var value: ChartValue { .member("AnnotationPosition", rawValue) }
    }

    /// How an annotation is kept in the chart: each way left to the chart, kept in the chart or the plot, or let out.
    public struct AnnotationOverflowResolution: Sendable {
        public enum Strategy: Sendable {
            case automatic, disabled
            case fit(to: Boundary)
        }

        public enum Boundary: String, Sendable { case chart, plot }

        var x: Strategy
        var y: Strategy

        public init(x: Strategy = .automatic, y: Strategy = .automatic) { (self.x, self.y) = (x, y) }
        public static let automatic = Self()

        var value: ChartValue {
            func strategy(_ strategy: Strategy) -> ChartValue {
                switch strategy {
                case .automatic: .member("AnnotationOverflowResolution.Strategy", "automatic")
                case .disabled: .member("AnnotationOverflowResolution.Strategy", "disabled")
                case .fit(let boundary):
                    .member(
                        "AnnotationOverflowResolution.Strategy",
                        "fit",
                        ["to": .member("AnnotationOverflowResolution.Boundary", boundary.rawValue)]
                    )
                }
            }
            return .member("AnnotationOverflowResolution", "init", ["x": strategy(x), "y": strategy(y)])
        }
    }

    /// A style a mark is filled or stroked with where it isn't a color: a level of the text's colors (`.secondary`), a
    /// linear gradient, a color's own gradient, or any other style SwiftUI fills with.
    public struct ChartShapeStyle: Sendable {
        let value: ChartValue

        private static func level(_ name: String, _ style: HierarchicalShapeStyle) -> Self {
            Self(value: .member("ShapeStyle", name, made: ChartMade(style: { AnyShapeStyle(style) })))
        }
        public static let primary = level("primary", .primary)
        public static let secondary = level("secondary", .secondary)
        public static let tertiary = level("tertiary", .tertiary)
        public static let quaternary = level("quaternary", .quaternary)

        public static func color(_ color: Color) -> Self { Self(value: .color(color)) }

        /// From `startPoint` to `endPoint` of each mark's frame (the plot's, `alignsMarkStylesWithPlotArea()`), its
        /// colors blended as SwiftUI blends them.
        public static func linearGradient(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) -> Self {
            Self(
                value: .member(
                    "ShapeStyle",
                    "linearGradient",
                    [
                        "colors": .array(colors.map(ChartValue.color)), "startPoint": .unitPoint(startPoint),
                        "endPoint": .unitPoint(endPoint),
                    ],
                    made: ChartMade(style: {
                        AnyShapeStyle(LinearGradient(colors: colors, startPoint: startPoint, endPoint: endPoint))
                    })
                )
            )
        }

        public static func linearGradient(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) -> Self {
            let written: [ChartValue] = stops.map { stop in
                .member("Gradient.Stop", "Stop", ["color": .color(stop.color), "location": .number(stop.location)])
            }
            return Self(
                value: .member(
                    "ShapeStyle",
                    "linearGradient",
                    ["stops": .array(written), "startPoint": .unitPoint(startPoint), "endPoint": .unitPoint(endPoint)],
                    made: ChartMade(style: {
                        AnyShapeStyle(LinearGradient(stops: stops, startPoint: startPoint, endPoint: endPoint))
                    })
                )
            )
        }

        /// The color's own gradient (`Color.gradient`), lighter at the top.
        public static func gradient(_ color: Color) -> Self {
            Self(value: .member("Color", "gradient", ["self": .color(color)], made: ChartMade(style: { AnyShapeStyle(color.gradient) })))
        }

        /// Any style SwiftUI fills with, drawn as SwiftUI draws it.
        public static func style(_ style: some ShapeStyle) -> Self {
            let made = AnyShapeStyle(style)
            return Self(value: .member("ShapeStyle", "·style \(ChartKeys.next())", made: ChartMade(style: { made })))
        }

        /// As much seen as `opacity` says.
        public func opacity(_ opacity: Double) -> Self {
            let base = value
            let style: AnyShapeStyle? = if case .symbol(let symbol) = base { symbol.made?.style } else { nil }
            return Self(
                value: .member(
                    "ShapeStyle",
                    "opacity",
                    ["self": base, "opacity": .number(opacity)],
                    made: ChartMade(style: { style.map { AnyShapeStyle($0.opacity(opacity)) } })
                )
            )
        }
    }

    /// How a scale maps values: linear, log and the rest, as Swift Charts' `ScaleType`.
    public enum ScaleType: Sendable {
        case linear, log, squareRoot, date, category
        case symmetricLog(slopeAtZero: Double = 1)
        case power(exponent: Double)

        var value: ChartValue {
            switch self {
            case .linear: .member("ScaleType", "linear")
            case .log: .member("ScaleType", "log")
            case .squareRoot: .member("ScaleType", "squareRoot")
            case .date: .member("ScaleType", "date")
            case .category: .member("ScaleType", "category")
            case .symmetricLog(let slope): .member("ScaleType", "symmetricLog", ["slopeAtZero": .number(slope)])
            case .power(let exponent): .member("ScaleType", "power", ["exponent": .number(exponent)])
            }
        }
    }

    /// Room left at a scale's ends inside the plot (`.plotDimension(startPadding:endPadding:)`).
    public struct PositionScaleRange: Sendable {
        let value: ChartValue

        public static func plotDimension(startPadding: CGFloat = 0, endPadding: CGFloat = 0) -> Self {
            Self(
                value: .member(
                    "PositionScaleRange",
                    "plotDimension",
                    ["startPadding": .number(startPadding), "endPadding": .number(endPadding)]
                )
            )
        }

        public static func plotDimension(padding: CGFloat) -> Self {
            Self(value: .member("PositionScaleRange", "plotDimension", ["padding": .number(padding)]))
        }
    }

    /// Where scrolling comes to rest: on a value a multiple of `unit`, or a date matching `matching`; a swipe going on to
    /// the next page (`majorAlignment: .page`), as Swift Charts' `.valueAligned(…)`.
    public struct ChartScrollTargetBehavior: Sendable {
        let value: ChartValue

        public enum MajorValueAlignment: Sendable {
            case page
            case unit(Double)
            case matching(DateComponents)

            var value: ChartValue {
                switch self {
                case .page: .member("MajorValueAlignment", "page")
                case .unit(let unit): .member("MajorValueAlignment", "unit", ["unit": .number(unit)])
                case .matching(let components):
                    .member("MajorValueAlignment", "matching", ["components": .components(components)])
                }
            }
        }

        public enum LimitBehavior: String { case automatic, always, never }

        public static func valueAligned(
            unit: Double,
            majorAlignment: MajorValueAlignment? = nil,
            limitBehavior: LimitBehavior = .automatic
        ) -> Self {
            Self(
                value: .member(
                    "ChartScrollTargetBehavior",
                    "valueAligned",
                    [
                        "unit": .number(unit), "majorAlignment": majorAlignment?.value,
                        "limitBehavior": .member("ValueAlignedLimitBehavior", limitBehavior.rawValue),
                    ]
                )
            )
        }

        public static func valueAligned(
            matching: DateComponents,
            majorAlignment: MajorValueAlignment? = nil,
            limitBehavior: LimitBehavior = .automatic
        ) -> Self {
            Self(
                value: .member(
                    "ChartScrollTargetBehavior",
                    "valueAligned",
                    [
                        "matching": .components(matching), "majorAlignment": majorAlignment?.value,
                        "limitBehavior": .member("ValueAlignedLimitBehavior", limitBehavior.rawValue),
                    ]
                )
            )
        }
    }
#endif
