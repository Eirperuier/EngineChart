#if canImport(SwiftUI)
    package import Foundation

    /// What `.value(label, x)` plots, read from its value: a date, a number or a name.
    package enum Plots {
        package enum Datum {
            case date(Date)
            case number(Double)
            case text(String)
        }

        /// A time is a date; text that reads as one too (`ChartValues.readsDate`); other text is a category.
        package static func datum(_ value: ChartValue?) -> Datum? {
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
        package static func binRange(_ value: ChartValue?) -> (low: Datum, high: Datum)? {
            guard case .object(let bin)? = value, bin.count == 2, let low = datum(bin["lowerBound"]),
                let high = datum(bin["upperBound"])
            else { return nil }
            switch (low, high) {
            case (.number, .number), (.date, .date): return (low, high)
            default: return nil
            }
        }
    }
#endif
