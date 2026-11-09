#if canImport(Charts)
    import Charts
    import Foundation

    /// `.value(label, x)` arguments, or `.value(label, date, unit: .day)`,
    /// typed the way Swift Charts needs: all values bound to one axis of a
    /// mark share a type (dates, numbers or text), decided from the data.
    enum Plots {
        case date([PlottableValue<Date>])
        case number([PlottableValue<Double>])
        case text([PlottableValue<String>])

        /// The values in order; nil when missing or of mixed kinds.
        init?(_ values: [ChartValue?]) {
            var dates: [PlottableValue<Date>] = []
            var numbers: [PlottableValue<Double>] = []
            var texts: [PlottableValue<String>] = []
            for value in values {
                guard case .symbol(let symbol)? = value, symbol.name == "value" else { return nil }
                let label = ChartValues.string(symbol.arguments["label"]) ?? ""
                // A bin, plotted as its band: Swift Charts' own ChartBinRange, which only binning makes.
                if let bin = Plots.binRange(symbol.arguments["value"]) {
                    switch bin {
                    case (.number(let low), .number(let high)):
                        numbers.append(.value(label, NumberBins(thresholds: [low, high])[0]))
                    case (.date(let low), .date(let high)):
                        dates.append(.value(label, DateBins(thresholds: [low, high])[0]))
                    default: return nil
                    }
                    continue
                }
                switch Plots.datum(symbol.arguments["value"]) {
                case .date(let date):
                    if let unit = ChartValues.calendarComponent(symbol.arguments["unit"]) {
                        dates.append(.value(label, date, unit: unit))
                    } else {
                        dates.append(.value(label, date))
                    }
                case .number(let number): numbers.append(.value(label, number))
                case .text(let text): texts.append(.value(label, text))
                case nil: return nil
                }
            }
            switch (dates.count, numbers.count, texts.count) {
            case (values.count, _, _): self = .date(dates)
            case (_, values.count, _): self = .number(numbers)
            case (_, _, values.count): self = .text(texts)
            default: return nil
            }
        }

        enum Datum {
            case date(Date)
            case number(Double)
            case text(String)
        }

        /// A time is a date; text that reads as one too (`ChartValues.readsDate`); other text is a category.
        static func datum(_ value: ChartValue?) -> Datum? {
            switch value {
            case .date(let date): .date(date)
            case .number(let number): .number(number)
            case .bool(let bool): .number(bool ? 1 : 0)
            case .string(let string): ChartValues.date(value).map(Datum.date) ?? .text(string)
            default: nil
            }
        }

        /// A bin of `NumberBins` or `DateBins`, `{lowerBound, upperBound}`, plotted as its band: its bounds, both numbers
        /// or both dates.
        static func binRange(_ value: ChartValue?) -> (low: Datum, high: Datum)? {
            guard case .object(let bin)? = value, bin.count == 2, let low = datum(bin["lowerBound"]),
                let high = datum(bin["upperBound"])
            else { return nil }
            switch (low, high) {
            case (.number, .number), (.date, .date): return (low, high)
            default: return nil
            }
        }

        func accept<V: PlotVisitor>(_ visitor: V) -> V.Result {
            switch self {
            case .date(let values): visitor.visit(values)
            case .number(let values): visitor.visit(values)
            case .text(let values): visitor.visit(values)
            }
        }
    }

    protocol PlotVisitor {
        associatedtype Result
        func visit<P: Plottable>(_ values: [PlottableValue<P>]) -> Result
    }

    /// Builds a mark from its x and y values, whatever their types.
    protocol MarkBuilder {
        func build<X: Plottable, Y: Plottable>(x: [PlottableValue<X>], y: [PlottableValue<Y>]) -> AnyChartContent?
    }

    extension MarkBuilder {
        /// Opens both axes' types. An axis without values is read as numbers.
        func build(x: Plots?, y: Plots?) -> AnyChartContent? {
            (x ?? .number([])).accept(OpenX(y: y ?? .number([]), builder: self))
        }
    }

    private struct OpenX<B: MarkBuilder>: PlotVisitor {
        let y: Plots
        let builder: B

        func visit<X: Plottable>(_ x: [PlottableValue<X>]) -> AnyChartContent? {
            y.accept(OpenY(x: x, builder: builder))
        }
    }

    private struct OpenY<X: Plottable, B: MarkBuilder>: PlotVisitor {
        let x: [PlottableValue<X>]
        let builder: B

        func visit<Y: Plottable>(_ y: [PlottableValue<Y>]) -> AnyChartContent? {
            builder.build(x: x, y: y)
        }
    }
#endif
