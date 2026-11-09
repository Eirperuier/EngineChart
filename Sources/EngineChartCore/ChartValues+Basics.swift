#if canImport(SwiftUI)
    package import SwiftUI

    // Values as the engine reads them where it draws: numbers, words, dates, SwiftUI's members by name, and what a
    // language made of a style, a stroke, a font or a date format (`ChartSymbol.made`).
    extension ChartValues {
        package static func number(_ value: ChartValue?) -> CGFloat? {
            value?.number.map { CGFloat($0) }
        }

        /// A whole number, saturating; nil for non-numbers and NaN.
        package static func integer(_ value: ChartValue?) -> Int? {
            guard let number = value?.number, !number.isNaN else { return nil }
            return Int(max(min(number, Double(Int32.max)), Double(Int32.min)))
        }

        /// Words: words as they are, anything else as written.
        package static func string(_ value: ChartValue?) -> String? {
            guard let value, !value.isNull else { return nil }
            if case .string(let string) = value { return string }
            return text(value)
        }

        /// A value written out: a whole number without its point, a member with what it was written with.
        package static func text(_ value: ChartValue) -> String {
            switch value {
            case .null: return "nil"
            case .bool(let bool): return bool ? "true" : "false"
            case .number(let number):
                if number.rounded() == number, abs(number) < 1e15 { return String(Int(number)) }
                return String(number)
            case .string(let string): return string
            case .date(let date): return date.formatted(.iso8601)
            case .array(let items): return "[" + items.map(text).joined(separator: ", ") + "]"
            case .object(let object):
                return "{" + object.keys.sorted().map { "\($0): \(object[$0].map(text) ?? "")" }.joined(separator: ", ") + "}"
            case .symbol(let symbol):
                if symbol.arguments.isEmpty { return ".\(symbol.name)" }
                let arguments = symbol.arguments.keys.sorted().map { "\($0): \(symbol.arguments[$0].map(text) ?? "")" }
                return ".\(symbol.name)(\(arguments.joined(separator: ", ")))"
            case .binding: return "binding"
            }
        }

        private static func name(_ value: ChartValue?) -> String? {
            guard case .symbol(let symbol)? = value else { return nil }
            return symbol.name
        }

        /// The date it is: a date, or words that read as one where the language that wrote them reads dates from words
        /// (`readsDate`).
        package static func date(_ value: ChartValue?) -> Date? {
            switch value {
            case .date(let date)?: date
            case .string(let string)?: readsDate(string)
            default: nil
            }
        }

        /// How words are read as a date (`ChartValue.readsDate`).
        package static var readsDate: (String) -> Date? { ChartValue.readsDate }

        /// A date as the chart writes it back (a selection, a scroll position).
        package static func moment(_ date: Date) -> ChartValue { .date(date) }

        package static func binding(_ value: ChartValue?) -> Binding<ChartValue>? {
            guard case .binding(let binding)? = value else { return nil }
            return binding.binding
        }

        /// What a binding holds (`ChartBinding.kind`).
        package static func bindingKind(_ value: ChartValue?) -> String? {
            guard case .binding(let binding)? = value else { return nil }
            return binding.kind
        }

        // MARK: Made by the language that wrote them

        private static func made(_ value: ChartValue?) -> ChartMade? {
            guard case .symbol(let symbol)? = value else { return nil }
            return symbol.made
        }

        package static func color(_ value: ChartValue?) -> Color? { made(value)?.color }
        package static func shapeStyle(_ value: ChartValue?) -> AnyShapeStyle? { made(value)?.style }
        package static func strokeStyle(_ value: ChartValue?) -> StrokeStyle? { made(value)?.stroke }
        package static func font(_ value: ChartValue?) -> Font? { made(value)?.font }
        package static func shape(_ value: ChartValue?) -> AnyShape? { made(value)?.shape }
        package static func dateFormat(_ value: ChartValue?) -> Date.FormatStyle? { made(value)?.dateFormat }

        /// A gradient's stops or colors as written (`LinearGradient(colors:…)`, `stops:`, `Gradient(…)`).
        package static func gradient(_ arguments: [String: ChartValue]) -> Gradient? {
            if case .symbol(let gradient)? = arguments["gradient"] { return self.gradient(gradient.arguments) }
            // `.colorSpace(…)` on a gradient: the gradient it's called on.
            if case .symbol(let base)? = arguments["self"] { return self.gradient(base.arguments) }
            if case .array(let items)? = arguments["stops"] {
                return Gradient(
                    stops: items.compactMap { item in
                        guard case .symbol(let stop) = item, let color = color(stop.arguments["color"]) else { return nil }
                        return Gradient.Stop(color: color, location: number(stop.arguments["location"]) ?? 0)
                    }
                )
            }
            guard case .array(let items)? = arguments["colors"] else { return nil }
            return Gradient(colors: items.compactMap { color($0) })
        }

        // MARK: SwiftUI's members by name

        package static func alignment(_ value: ChartValue?) -> Alignment? {
            switch name(value) {
            case "center": .center
            case "leading": .leading
            case "trailing": .trailing
            case "top": .top
            case "bottom": .bottom
            case "topLeading": .topLeading
            case "topTrailing": .topTrailing
            case "bottomLeading": .bottomLeading
            case "bottomTrailing": .bottomTrailing
            case "leadingFirstTextBaseline": .leadingFirstTextBaseline
            case "centerFirstTextBaseline": .centerFirstTextBaseline
            case "trailingFirstTextBaseline": .trailingFirstTextBaseline
            case "leadingLastTextBaseline": .leadingLastTextBaseline
            case "centerLastTextBaseline": .centerLastTextBaseline
            case "trailingLastTextBaseline": .trailingLastTextBaseline
            default: nil
            }
        }

        package static func unitPoint(_ value: ChartValue?) -> UnitPoint? {
            guard case .symbol(let symbol)? = value else { return nil }
            switch symbol.name {
            case "zero": return .zero
            case "center": return .center
            case "leading": return .leading
            case "trailing": return .trailing
            case "top": return .top
            case "bottom": return .bottom
            case "topLeading": return .topLeading
            case "topTrailing": return .topTrailing
            case "bottomLeading": return .bottomLeading
            case "bottomTrailing": return .bottomTrailing
            case "UnitPoint":
                return UnitPoint(x: symbol.arguments["x"]?.number ?? 0, y: symbol.arguments["y"]?.number ?? 0)
            default: return nil
            }
        }

        package static func axes(_ value: ChartValue?) -> Axis.Set? {
            if case .array(let items)? = value {
                return items.reduce(into: Axis.Set()) { set, item in axes(item).map { set.formUnion($0) } }
            }
            switch name(value) {
            case "horizontal": return .horizontal
            case "vertical": return .vertical
            default: return nil
            }
        }
    }
#endif
