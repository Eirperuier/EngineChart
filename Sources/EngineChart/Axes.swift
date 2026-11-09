#if canImport(SwiftUI)
    public import SwiftUI

    /// An axis's marks, as `chartXAxis { … }` holds them: `AxisMarks`, each an axis of its own, drawn in turn.
    public protocol AxisContent {
        func axisNodes(in place: ChartPlace) -> [ChartNode]
    }

    @resultBuilder public enum AxisContentBuilder {
        public static func buildBlock(_ parts: any AxisContent...) -> AxisContentGroup { AxisContentGroup(parts: parts) }
        public static func buildOptional(_ part: (any AxisContent)?) -> AxisContentGroup {
            AxisContentGroup(parts: part.map { [$0] } ?? [])
        }
        public static func buildEither(first part: any AxisContent) -> AxisContentGroup { AxisContentGroup(parts: [part]) }
        public static func buildEither(second part: any AxisContent) -> AxisContentGroup { AxisContentGroup(parts: [part]) }
    }

    public struct AxisContentGroup: AxisContent {
        let parts: [any AxisContent]

        public func axisNodes(in place: ChartPlace) -> [ChartNode] {
            parts.enumerated().flatMap { index, part in part.axisNodes(in: place.at(index)) }
        }
    }

    /// One of an axis's marks at a value: its grid line, its tick, its label.
    public protocol AxisMark {
        func axisMarkNodes(in place: ChartPlace) -> [ChartNode]
    }

    @resultBuilder public enum AxisMarkBuilder {
        public static func buildBlock(_ parts: any AxisMark...) -> AxisMarkGroup { AxisMarkGroup(parts: parts) }
        public static func buildOptional(_ part: (any AxisMark)?) -> AxisMarkGroup { AxisMarkGroup(parts: part.map { [$0] } ?? []) }
        public static func buildEither(first part: any AxisMark) -> AxisMarkGroup { AxisMarkGroup(parts: [part]) }
        public static func buildEither(second part: any AxisMark) -> AxisMarkGroup { AxisMarkGroup(parts: [part]) }
    }

    public struct AxisMarkGroup: AxisMark {
        let parts: [any AxisMark]

        public func axisMarkNodes(in place: ChartPlace) -> [ChartNode] {
            parts.enumerated().flatMap { index, part in part.axisMarkNodes(in: place.at(index)) }
        }
    }

    /// A value on an axis, as `AxisMarks { value in … }` is given it: the value, read as what's plotted along the axis
    /// (`value.as(Date.self)`), its index among the axis's values and their count.
    public struct AxisValue {
        let written: ChartAxisValue

        public var index: Int { written.index }
        public var count: Int { written.count }

        public func `as`<Value>(_ type: Value.Type) -> Value? {
            switch written.value {
            case .date(let date): return date as? Value ?? date.timeIntervalSince1970 as? Value
            case .number(let number):
                if Value.self == Int.self { return Int(number) as? Value }
                if Value.self == Date.self { return Date(timeIntervalSince1970: number) as? Value }
                return number as? Value ?? Float(number) as? Value ?? CGFloat(number) as? Value
            case .string(let string): return string as? Value
            default: return nil
            }
        }
    }

    /// Which values an axis marks: Swift Charts' own (about `desiredCount`), a stride, or the values given.
    public struct AxisMarkValues: Sendable {
        let value: ChartValue?

        public static let automatic = Self(value: nil)

        public static func automatic(desiredCount: Int) -> Self {
            Self(value: .member("AxisMarkValues", "automatic", ["desiredCount": .number(Double(desiredCount))]))
        }

        public static func stride(by step: Double) -> Self {
            Self(value: .member("AxisMarkValues", "stride", ["by": .number(step)]))
        }

        public static func stride(by component: Calendar.Component, count: Int = 1) -> Self {
            Self(value: .member("AxisMarkValues", "stride", ["by": .unit(component), "count": .number(Double(count))]))
        }

        public static func values(_ values: [Double]) -> Self { Self(value: .array(values.map { .number($0) })) }
        public static func values(_ values: [Date]) -> Self { Self(value: .array(values.map { .date($0) })) }
    }

    /// How an axis's labels stand to the plot: Swift Charts' own, centered on their values, inside the plot, or over
    /// their lines beside it.
    public enum AxisMarkPreset: String { case automatic, aligned, inset, extended }

    /// Which side of the plot an axis stands on.
    public enum AxisMarkPosition: String { case automatic, leading, trailing, top, bottom }

    /// An axis: its marks at each of its values, Swift Charts' own (a grid line, a tick on x and the value) or as
    /// `content` says for each.
    public struct AxisMarks: AxisContent {
        let arguments: [String: ChartValue?]
        let content: ((AxisValue) -> any AxisMark)?

        public init(
            preset: AxisMarkPreset = .automatic,
            position: AxisMarkPosition = .automatic,
            values: AxisMarkValues = .automatic
        ) {
            arguments = Self.arguments(preset, position, values)
            content = nil
        }

        public init(
            preset: AxisMarkPreset = .automatic,
            position: AxisMarkPosition = .automatic,
            values: AxisMarkValues = .automatic,
            @AxisMarkBuilder content: @escaping (AxisValue) -> some AxisMark
        ) {
            arguments = Self.arguments(preset, position, values)
            self.content = content
        }

        private static func arguments(_ preset: AxisMarkPreset, _ position: AxisMarkPosition, _ values: AxisMarkValues)
            -> [String: ChartValue?]
        {
            [
                "preset": preset == .automatic ? nil : .member("AxisMarkPreset", preset.rawValue),
                "position": position == .automatic ? nil : .member("AxisMarkPosition", position.rawValue),
                "values": values.value,
            ]
        }

        public func axisNodes(in place: ChartPlace) -> [ChartNode] {
            var node = ChartNode(
                id: place.id,
                component: "AxisMarks",
                form: "AxisMarks(preset:position:values:content:)",
                arguments: arguments.compactMapValues { $0 }
            )
            if let content {
                node.layoutContent["content"] = ChartLayoutContent(key: ChartKeys.next()) { value in
                    content(AxisValue(written: value)).axisMarkNodes(in: place.at(0))
                }
            }
            return [node]
        }
    }

    /// A line across the plot at the value (up it on x), dashed on x as Swift Charts' own.
    public struct AxisGridLine: AxisMark {
        var node: ChartNode

        public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) {
            node = ChartNode(
                id: ChartNodeID(written: "AxisGridLine"),
                component: "AxisGridLine",
                arguments: ["centered": centered.map(ChartValue.bool), "stroke": stroke.map(ChartValue.stroke)].compactMapValues { $0 }
            )
        }

        public func axisMarkNodes(in place: ChartPlace) -> [ChartNode] { [node.placed(place)] }
    }

    /// A tick at the value past the plot's edge, `length` points long (Swift Charts' own where none is given); a round
    /// one 0 long a dot on the edge.
    public struct AxisTick: AxisMark {
        var node: ChartNode

        public init(centered: Bool? = nil, length: CGFloat? = nil, stroke: StrokeStyle? = nil) {
            node = ChartNode(
                id: ChartNodeID(written: "AxisTick"),
                component: "AxisTick",
                arguments: [
                    "centered": centered.map(ChartValue.bool), "length": length.map { .number($0) },
                    "stroke": stroke.map(ChartValue.stroke),
                ].compactMapValues { $0 }
            )
        }

        public func axisMarkNodes(in place: ChartPlace) -> [ChartNode] { [node.placed(place)] }
    }

    /// The value written at its mark: as Swift Charts writes it, in a date `format`, or the words given.
    public struct AxisValueLabel: AxisMark {
        var node: ChartNode

        public init(
            _ label: String? = nil,
            format: Date.FormatStyle? = nil,
            centered: Bool? = nil,
            anchor: UnitPoint? = nil,
            orientation: Orientation = .horizontal,
            horizontalSpacing: CGFloat? = nil,
            verticalSpacing: CGFloat? = nil
        ) {
            node = ChartNode(
                id: ChartNodeID(written: "AxisValueLabel"),
                component: "AxisValueLabel",
                arguments: [
                    "label": label.map(ChartValue.string), "format": format.map(ChartValue.dateFormat),
                    "centered": centered.map(ChartValue.bool), "anchor": anchor.map(ChartValue.unitPoint),
                    "orientation": orientation == .horizontal ? nil : .member("AxisValueLabelOrientation", orientation.rawValue),
                    "horizontalSpacing": horizontalSpacing.map { .number($0) },
                    "verticalSpacing": verticalSpacing.map { .number($0) },
                ].compactMapValues { $0 }
            )
        }

        /// Which way it reads: across, or turned to read down (`.vertical`) or up (`.verticalReversed`).
        public enum Orientation: String { case horizontal, vertical, verticalReversed }

        public func axisMarkNodes(in place: ChartPlace) -> [ChartNode] { [node.placed(place)] }
    }

    extension AxisGridLine {
        public func foregroundStyle(_ color: Color) -> Self { with("foregroundStyle", ["style": .color(color)]) }
        public func foregroundStyle(_ style: ChartShapeStyle) -> Self { with("foregroundStyle", ["style": style.value]) }

        private func with(_ name: String, _ arguments: [String: ChartValue]) -> Self {
            var mark = self
            mark.node.modifiers.append(ChartModifier(name: name, arguments: arguments))
            return mark
        }
    }

    extension AxisTick {
        public func foregroundStyle(_ color: Color) -> Self { with("foregroundStyle", ["style": .color(color)]) }
        public func foregroundStyle(_ style: ChartShapeStyle) -> Self { with("foregroundStyle", ["style": style.value]) }

        private func with(_ name: String, _ arguments: [String: ChartValue]) -> Self {
            var mark = self
            mark.node.modifiers.append(ChartModifier(name: name, arguments: arguments))
            return mark
        }
    }

    extension AxisValueLabel {
        public func foregroundStyle(_ color: Color) -> Self { with("foregroundStyle", ["style": .color(color)]) }
        public func foregroundStyle(_ style: ChartShapeStyle) -> Self { with("foregroundStyle", ["style": style.value]) }
        public func font(_ font: Font) -> Self { with("font", ["font": .font(font)]) }

        private func with(_ name: String, _ arguments: [String: ChartValue]) -> Self {
            var mark = self
            mark.node.modifiers.append(ChartModifier(name: name, arguments: arguments))
            return mark
        }
    }

    extension ChartNode {
        /// This node where it stands.
        func placed(_ place: ChartPlace) -> ChartNode {
            var node = self
            node.id = place.id
            return node
        }
    }
#endif
