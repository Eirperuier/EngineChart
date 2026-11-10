#if canImport(Charts) && !NO_SWIFT_CHARTS
    import ChartEngine
    import Charts
    import EngineChartCore
    import SwiftUI

    /// Values as written, read as Swift Charts' own types.
    extension ChartValues {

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

        static func axisPosition(_ value: ChartValue?) -> AxisMarkPosition {
            switch Self.symbol(value)?.name {
            case "leading": .leading
            case "trailing": .trailing
            case "top": .top
            case "bottom": .bottom
            default: .automatic
            }
        }

        static func axisPreset(_ value: ChartValue?) -> AxisMarkPreset {
            switch Self.symbol(value)?.name {
            case "extended": .extended
            case "aligned": .aligned
            case "inset": .inset
            default: .automatic
            }
        }

        /// `AxisValueLabel(orientation:)`.
        static func labelOrientation(_ value: ChartValue?) -> AxisValueLabelOrientation {
            switch Self.symbol(value)?.name {
            case "horizontal": .horizontal
            case "vertical": .vertical
            case "verticalReversed": .verticalReversed
            default: .automatic
            }
        }

        /// `AxisValueLabel(collisionResolution:)`, nil where none is written.
        static func collisionResolution(_ value: ChartValue?) -> AxisValueLabelCollisionResolution? {
            guard let symbol = Self.symbol(value) else { return nil }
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

        static func annotationPosition(_ value: ChartValue?) -> AnnotationPosition {
            switch Self.symbol(value)?.name {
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
            switch Self.symbol(value)?.name {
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
            if let symbol = Self.symbol(value), symbol.name == "strokeBorder",
                let shape = chartSymbol(symbol.arguments["self"])
            {
                return AnyChartSymbolShape(shape.strokeBorder(lineWidth: number(symbol.arguments["lineWidth"]) ?? 1))
            }
            return chartSymbol(value).map { AnyChartSymbolShape($0) }
        }

        static func chartSymbol(_ value: ChartValue?) -> BasicChartSymbolShape? {
            switch Self.symbol(value)?.name {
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
            guard let symbol = Self.symbol(value), symbol.type == "ScaleType" else { return nil }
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

        /// `.automatic(desiredCount: 3)`, `.stride(by: 10)`, `.stride(by: .hour, count: 3)`.
        static func axisMarkValues(_ value: ChartValue?) -> AxisMarkValues? {
            guard let symbol = Self.symbol(value), symbol.type == "AxisMarkValues" else { return nil }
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
    }
#endif
