import Foundation

/// How values stand along y when not evenly (`chartYScale(type:)`): the plot is laid out over the warped
/// values, the axis's values chosen among the values themselves. As Swift Charts does it (iOS 27, measured):
/// a log scale from and to powers of ten, its values the powers between; a symmetric log through 0 as
/// log10(1 + |v| / slope), its values 0 and the signed powers of ten well off 0; square root and powers with the axis's
/// usual values, rounded out as a linear scale's.
public enum ScaleWarp: Sendable, Equatable {
    case log
    case squareRoot
    case power(Double)
    case symmetricLog(Double)

    /// The least value a log scale takes: none of it is 0 or below.
    static let least = 1e-9

    public func apply(_ value: Double) -> Double {
        switch self {
        case .log: log10(max(value, Self.least))
        case .squareRoot: value < 0 ? -(-value).squareRoot() : value.squareRoot()
        case .power(let exponent): value < 0 ? -pow(-value, exponent) : pow(value, exponent)
        case .symmetricLog(let slope): (value < 0 ? -1 : 1) * log10(1 + abs(value) / max(slope, Self.least))
        }
    }

    public func invert(_ warped: Double) -> Double {
        switch self {
        case .log: pow(10, warped)
        case .squareRoot: warped < 0 ? -(warped * warped) : warped * warped
        case .power(let exponent): warped < 0 ? -pow(-warped, 1 / exponent) : pow(warped, 1 / exponent)
        case .symmetricLog(let slope): (warped < 0 ? -1 : 1) * (pow(10, abs(warped)) - 1) * max(slope, Self.least)
        }
    }

    /// `low` and `high` rounded out: to powers of ten for the logs, else as `linear` rounds them.
    public func rounded(_ low: Double, _ high: Double, linear: (Double, Double) -> (Double, Double)) -> (Double, Double) {
        func power(_ value: Double, up: Bool) -> Double {
            guard value != 0 else { return 0 }
            let exponent = log10(abs(value))
            let whole = (value > 0) == up ? exponent.rounded(.up) : exponent.rounded(.down)
            return (value < 0 ? -1 : 1) * pow(10, whole)
        }
        switch self {
        case .log:
            let low = max(low, Self.least)
            return (pow(10, log10(low).rounded(.down)), pow(10, log10(max(high, low)).rounded(.up)))
        case .symmetricLog: return (power(low, up: false), power(high, up: true))
        case .squareRoot, .power: return linear(low, high)
        }
    }

    /// The axis's values from `low` to `high` where the warp chooses them: the powers of ten (signed, and 0,
    /// for a symmetric log); nil where they're the axis's usual ones.
    public func values(_ low: Double, _ high: Double) -> [Double]? {
        switch self {
        case .log:
            let from = Int((log10(max(low, Self.least)) - 1e-9).rounded(.up))
            let to = Int(log10(max(high, Self.least)).rounded(.down))
            guard from <= to else { return [] }
            return (from...to).map { pow(10, Double($0)) }.filter { $0 >= low * (1 - 1e-9) && $0 <= high * (1 + 1e-9) }
        case .symmetricLog:
            var values: [Double] = []
            if low <= 0, high >= 0 { values.append(0) }
            // Powers of ten from the first that stands well off 0: 10 for a slope of 1 (iOS 27, measured: no ±1).
            for exponent in 0...15 {
                let magnitude = pow(10, Double(exponent))
                guard apply(magnitude) >= 0.9 else { continue }
                if magnitude <= high * (1 + 1e-9) { values.append(magnitude) }
                if -magnitude >= low * (1 + 1e-9) { values.append(-magnitude) }
            }
            return values.sorted()
        case .squareRoot, .power: return nil
        }
    }
}
