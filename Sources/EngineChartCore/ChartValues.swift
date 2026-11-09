#if canImport(SwiftUI)
    package import ChartEngine
    package import SwiftUI

    package enum ChartValues {
        package static func symbol(_ value: ChartValue?) -> ChartSymbol? {
            guard case .symbol(let symbol)? = value else { return nil }
            return symbol
        }

        /// A mark's size as written: points, `.fixed(80)`, `.ratio(0.6)` or `.inset(12)`; nil for `.automatic` or none.
        package static func markSize(_ value: ChartValue?) -> TileDrawing.BarWidth? {
            if let points = number(value) { return .fixed(Double(points)) }
            guard let symbol = symbol(value), let amount = symbol.arguments.values.first?.number else { return nil }
            switch symbol.name {
            case "fixed": return .fixed(amount)
            case "ratio": return .ratio(amount)
            case "inset": return .inset(amount)
            default: return nil
            }
        }

        package static func visibility(_ value: ChartValue?) -> Visibility {
            switch symbol(value)?.name {
            case "visible": .visible
            case "hidden": .hidden
            default: .automatic
            }
        }

        /// An `AnnotationPosition`'s name, as the engine lays things out by it: "top", "leading", …;
        /// "automatic" where none is written.
        package static func positionName(_ value: ChartValue?) -> String { symbol(value)?.name ?? "automatic" }

        /// `.plotDimension(startPadding:endPadding:)`, `.plotDimension(padding:)`: the room at each end.
        package static func plotPadding(_ value: ChartValue?) -> (Double, Double)? {
            guard let symbol = symbol(value), symbol.name == "plotDimension" else { return nil }
            if let padding = number(symbol.arguments["padding"]).map(Double.init) { return (padding, padding) }
            return (number(symbol.arguments["startPadding"]).map(Double.init) ?? 0, number(symbol.arguments["endPadding"]).map(Double.init) ?? 0)
        }

        /// A scale type as the engine warps y by it; nil for linear.
        package static func scaleWarp(_ value: ChartValue?) -> ScaleWarp? {
            guard let symbol = symbol(value), symbol.type == "ScaleType" else { return nil }
            switch symbol.name {
            case "log": return .log
            case "squareRoot": return .squareRoot
            case "symmetricLog": return .symmetricLog(number(symbol.arguments["slopeAtZero"]).map(Double.init) ?? 1)
            case "power": return number(symbol.arguments["exponent"]).map { .power(Double($0)) }
            default: return nil
            }
        }

        package static func isLog(_ value: ChartValue?) -> Bool {
            symbol(value).map { $0.type == "ScaleType" && $0.name == "log" } ?? false
        }

        package static func automaticDomain(_ value: ChartValue?) -> Bool? {
            guard let symbol = symbol(value), symbol.type == "ScaleDomain", symbol.name == "automatic" else {
                return nil
            }
            return symbol.arguments["includesZero"]?.isTruthy ?? true
        }

        /// `values:` as the engine takes them: automatic, a stride, or the values written.
        package static func axisValues(_ value: ChartValue?) -> AxisValues? {
            if case .array(let items)? = value {
                return .listed(
                    items.compactMap { item in
                        switch Plots.datum(item) {
                        case .number(let number)?: number
                        case .date(let date)?: date.timeIntervalSince1970
                        default: nil
                        }
                    }
                )
            }
            guard let symbol = symbol(value), symbol.type == "AxisMarkValues" else { return nil }
            let arguments = symbol.arguments
            switch symbol.name {
            case "automatic": return .automatic(desiredCount: integer(arguments["desiredCount"]))
            case "stride":
                if let step = number(arguments["by"]) { return .step(Double(step)) }
                guard let component = calendarComponent(arguments["by"]) else { return nil }
                return .stride(component, count: max(1, integer(arguments["count"]) ?? 1))
            default: return nil
            }
        }

        package static func calendarComponent(_ value: ChartValue?) -> Calendar.Component? {
            switch symbol(value)?.name {
            case "year": .year
            case "month": .month
            case "weekOfYear": .weekOfYear
            case "day": .day
            case "hour": .hour
            case "minute": .minute
            case "second": .second
            default: nil
            }
        }
    }
#endif
