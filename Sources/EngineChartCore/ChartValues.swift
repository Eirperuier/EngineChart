#if canImport(Charts)
    import ChartEngine
    import Charts
    import SwiftUI

    enum ChartValues {
        private static func symbol(_ value: ChartValue?) -> ChartSymbol? {
            guard case .symbol(let symbol)? = value else { return nil }
            return symbol
        }

        /// A mark's size as written: points, `.fixed(80)`, `.ratio(0.6)` or `.inset(12)`; nil for `.automatic` or none.
        static func markSize(_ value: ChartValue?) -> TileDrawing.BarWidth? {
            if let points = number(value) { return .fixed(Double(points)) }
            guard let symbol = symbol(value), let amount = symbol.arguments.values.first?.number else { return nil }
            switch symbol.name {
            case "fixed": return .fixed(amount)
            case "ratio": return .ratio(amount)
            case "inset": return .inset(amount)
            default: return nil
            }
        }

        static func markDimension(_ value: ChartValue?) -> MarkDimension {
            switch markSize(value) {
            case .fixed(let points)?: .fixed(points)
            case .ratio(let ratio)?: .ratio(ratio)
            case .inset(let inset)?: .inset(inset)
            case .automatic?, nil: .automatic
            }
        }

        static func markDimensions<Element>(_ value: ChartValue?) -> MarkDimensions<Element> {
            switch markSize(value) {
            case .fixed(let points)?: .fixed(points)
            case .ratio(let ratio)?: .ratio(ratio)
            case .inset(let inset)?: .inset(inset)
            case .automatic?, nil: .automatic
            }
        }

        static func visibility(_ value: ChartValue?) -> Visibility {
            switch symbol(value)?.name {
            case "visible": .visible
            case "hidden": .hidden
            default: .automatic
            }
        }

        static func axisPosition(_ value: ChartValue?) -> AxisMarkPosition {
            switch symbol(value)?.name {
            case "leading": .leading
            case "trailing": .trailing
            case "top": .top
            case "bottom": .bottom
            default: .automatic
            }
        }

        static func axisPreset(_ value: ChartValue?) -> AxisMarkPreset {
            switch symbol(value)?.name {
            case "extended": .extended
            case "aligned": .aligned
            case "inset": .inset
            default: .automatic
            }
        }

        /// `AxisValueLabel(orientation:)`.
        static func labelOrientation(_ value: ChartValue?) -> AxisValueLabelOrientation {
            switch symbol(value)?.name {
            case "horizontal": .horizontal
            case "vertical": .vertical
            case "verticalReversed": .verticalReversed
            default: .automatic
            }
        }

        /// `AxisValueLabel(collisionResolution:)`, nil where none is written.
        static func collisionResolution(_ value: ChartValue?) -> AxisValueLabelCollisionResolution? {
            guard let symbol = symbol(value) else { return nil }
            switch symbol.name {
            case "greedy":
                let priority = number(symbol.arguments["priority"]).map(Double.init)
                let spacing = number(symbol.arguments["minimumSpacing"]).map(Double.init)
                if priority == nil, spacing == nil { return .greedy }
                return .greedy(priority: priority ?? 0, minimumSpacing: spacing ?? 0)
            case "truncate": return .truncate
            case "disabled": return .disabled
            case "automatic": return .automatic
            default: return nil
            }
        }

        /// An `AnnotationPosition`'s name, as the engine lays things out by it: "top", "leading", …;
        /// "automatic" where none is written.
        static func positionName(_ value: ChartValue?) -> String { symbol(value)?.name ?? "automatic" }

        static func annotationPosition(_ value: ChartValue?) -> AnnotationPosition {
            switch symbol(value)?.name {
            case "top": .top
            case "bottom": .bottom
            case "leading": .leading
            case "trailing": .trailing
            case "overlay": .overlay
            case "topLeading": .topLeading
            case "topTrailing": .topTrailing
            case "bottomLeading": .bottomLeading
            case "bottomTrailing": .bottomTrailing
            default: .automatic
            }
        }

        static func interpolation(_ value: ChartValue?) -> InterpolationMethod? {
            switch symbol(value)?.name {
            case "linear": .linear
            case "catmullRom": .catmullRom
            case "cardinal": .cardinal
            case "monotone": .monotone
            case "stepStart": .stepStart
            case "stepCenter": .stepCenter
            case "stepEnd": .stepEnd
            default: nil
            }
        }

        /// A mark's symbol: a shape, or one outlined inside its edge (`.circle.strokeBorder(lineWidth: 2)`).
        static func chartSymbolShape(_ value: ChartValue?) -> AnyChartSymbolShape? {
            if let symbol = symbol(value), symbol.name == "strokeBorder",
                let shape = chartSymbol(symbol.arguments["self"])
            {
                return AnyChartSymbolShape(shape.strokeBorder(lineWidth: number(symbol.arguments["lineWidth"]) ?? 1))
            }
            return chartSymbol(value).map { AnyChartSymbolShape($0) }
        }

        static func chartSymbol(_ value: ChartValue?) -> BasicChartSymbolShape? {
            switch symbol(value)?.name {
            case "circle": .circle
            case "square": .square
            case "triangle": .triangle
            case "diamond": .diamond
            case "pentagon": .pentagon
            case "plus": .plus
            case "cross": .cross
            case "asterisk": .asterisk
            default: nil
            }
        }

        /// Whether `.automatic(includesZero:)` takes zero in; nil for any
        /// other domain.
        /// `.log`, `.squareRoot`, `.power(exponent: 2)` and the like.
        static func scaleType(_ value: ChartValue?) -> ScaleType? {
            guard let symbol = symbol(value), symbol.type == "ScaleType" else { return nil }
            switch symbol.name {
            case "linear": return .linear
            case "log": return .log
            case "squareRoot": return .squareRoot
            case "date": return .date
            case "category": return .category
            case "symmetricLog":
                return number(symbol.arguments["slopeAtZero"]).map { .symmetricLog(slopeAtZero: Double($0)) }
                    ?? .symmetricLog
            case "power": return number(symbol.arguments["exponent"]).map { .power(exponent: Double($0)) }
            default: return nil
            }
        }

        /// `.plotDimension(startPadding:endPadding:)`, `.plotDimension(padding:)`: the room at each end.
        static func plotPadding(_ value: ChartValue?) -> (Double, Double)? {
            guard let symbol = symbol(value), symbol.name == "plotDimension" else { return nil }
            if let padding = number(symbol.arguments["padding"]).map(Double.init) { return (padding, padding) }
            return (number(symbol.arguments["startPadding"]).map(Double.init) ?? 0, number(symbol.arguments["endPadding"]).map(Double.init) ?? 0)
        }

        /// A scale type as the engine warps y by it; nil for linear.
        static func scaleWarp(_ value: ChartValue?) -> ScaleWarp? {
            guard let symbol = symbol(value), symbol.type == "ScaleType" else { return nil }
            switch symbol.name {
            case "log": return .log
            case "squareRoot": return .squareRoot
            case "symmetricLog": return .symmetricLog(number(symbol.arguments["slopeAtZero"]).map(Double.init) ?? 1)
            case "power": return number(symbol.arguments["exponent"]).map { .power(Double($0)) }
            default: return nil
            }
        }

        static func isLog(_ value: ChartValue?) -> Bool {
            symbol(value).map { $0.type == "ScaleType" && $0.name == "log" } ?? false
        }

        static func automaticDomain(_ value: ChartValue?) -> Bool? {
            guard let symbol = symbol(value), symbol.type == "ScaleDomain", symbol.name == "automatic" else {
                return nil
            }
            return symbol.arguments["includesZero"]?.isTruthy ?? true
        }

        /// `.automatic(desiredCount: 3)`, `.stride(by: 10)`, `.stride(by: .hour, count: 3)`.
        static func axisMarkValues(_ value: ChartValue?) -> AxisMarkValues? {
            guard let symbol = symbol(value), symbol.type == "AxisMarkValues" else { return nil }
            let arguments = symbol.arguments
            switch symbol.name {
            case "automatic":
                return .automatic(desiredCount: integer(arguments["desiredCount"]))
            case "stride":
                if let step = number(arguments["by"]) { return .stride(by: Double(step)) }
                guard let component = calendarComponent(arguments["by"]) else { return nil }
                return .stride(by: component, count: max(1, integer(arguments["count"]) ?? 1))
            default:
                return nil
            }
        }

        /// `values:` as the engine takes them: automatic, a stride, or the values written.
        static func axisValues(_ value: ChartValue?) -> AxisValues? {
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

        static func calendarComponent(_ value: ChartValue?) -> Calendar.Component? {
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
