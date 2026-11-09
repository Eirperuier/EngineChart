import Foundation

/// Round values for a scale's lines: steps of 1, 2, 2.5 or 5 times a power of
/// ten, as Health spaces its gridlines, about `count` of them over the range.
public enum AxisTicks {
    /// The step for about `count` of them; nil for Swift Charts' own choice, `automatic`.
    public static func step(_ low: Double, _ high: Double, count: Int?) -> Double {
        guard let count else { return automatic(low, high) }
        return counted(low, high, count: count) { step in
            ((high + abs(high) * 1e-9) / step).rounded(.down) - ((low - abs(low) * 1e-9) / step).rounded(.up) + 1
        }
    }

    /// Swift Charts' step for about `count` marks over `low` to `high` rounded out to them, as a scale from what's
    /// plotted is (`.automatic(desiredCount:)` with no domain written; macOS 27, measured: 0 to 3 in 2 is 0 to 5 by 5,
    /// in 3 0 to 4 by 2; 0 to 23 in 3 is 0 to 40 by 20, in 4 0 to 30 by 10).
    public static func roundedStep(_ low: Double, _ high: Double, count: Int?) -> Double {
        guard let count else { return automatic(low, high) }
        return counted(low, high, count: count) { step in
            let bottom = ((low + abs(low) * 1e-9) / step).rounded(.down)
            return max(((high - abs(high) * 1e-9) / step).rounded(.up), bottom + 1) - bottom + 1
        }
    }

    /// Of the round steps, 1, 2 or 5 times a power of ten, or 2.5 times one where that's whole, the one `marks` makes
    /// nearest `count` of; of two as near, the finer (macOS 27, measured with counts 2 to 5 over ranges from 0 to 1 and
    /// 15,000: 0 to 10,000 in 2 is 0 and 10,000, not by 5,000; 0 to 40 in 2 by 25; 0 to 75 in 3 by 20, not 25 or 50).
    private static func counted(_ low: Double, _ high: Double, count: Int, marks: (Double) -> Double) -> Double {
        let span = max(high - low, .leastNonzeroMagnitude)
        let power = pow(10, floor(log10(span)))
        var best: (step: Double, off: Double)?
        for exponent in -3...1 {
            for factor in [1, 2, 2.5, 5] {
                let step = factor * power * pow(10, Double(exponent))
                if factor == 2.5, abs(step - step.rounded()) > step * 1e-9 { continue }
                let off = abs(marks(step) - Double(count))
                if best.map({ off < $0.off }) ?? true { best = (step, off) }
            }
        }
        return best?.step ?? automatic(low, high)
    }

    /// Swift Charts' step where no count is asked, on x or y (iOS 27, measured for highs from 1 to
    /// 15 000): of the round steps, 1, 2 or 5 times a power of ten, or 2.5 times one where that's whole,
    /// those that cover the range in 3 or 4 of them, the one reaching least past it; else in 2 —
    /// 1 to 3, 2 to 8 for 7, 5 to 10, 10 to 30, 20 to 60 for 45, 25 to 75 for 71, 25 to 100, 50 to 150
    /// for 110; 0.5 to 1.
    public static func automatic(_ low: Double, _ high: Double) -> Double {
        let span = max(high - low, .leastNonzeroMagnitude)
        let power = pow(10, floor(log10(span / 4)))
        // A hair past a round value (a range asked for with its end mark) still ends on it.
        let hair = span * 1e-6
        var covers: [(step: Double, reach: Double, count: Double)] = []
        for factor in [1, 2, 2.5, 5, 10, 20, 25, 50, 100] {
            let step = factor * power
            // 2.5 times a power of ten only where that's whole: 25, never 2.5 or 0.25.
            if factor == 2.5 || factor == 25, step.rounded() != step { continue }
            let bottom = ((low + hair) / step).rounded(.down) * step
            let top = max(((high - hair) / step).rounded(.up) * step, bottom + step)
            covers.append((step, top - bottom, ((top - bottom) / step).rounded()))
        }
        let best = covers.filter { $0.count >= 3 && $0.count <= 4 }.min { $0.reach < $1.reach }
            ?? covers.filter { $0.count == 2 }.first
        return best?.step ?? step(low, high, count: 3)
    }

    /// The values from the first step at or above `low` to the first at or above `high`.
    public static func nice(_ low: Double, _ high: Double, count: Int?) -> [Double] {
        let step = step(low, high, count: count)
        let first = (low / step).rounded(.up) * step
        let last = (high / step).rounded(.up) * step
        return stride(from: first, through: last + step / 1000, by: step).map { $0 }
    }

    /// The top a scale from `low` runs to for values up to `high`: the next
    /// round value, so the tallest bar or peak sits under the top line.
    public static func top(_ low: Double, _ high: Double, count: Int?) -> Double {
        let step = step(low, high, count: count)
        return max((high / step).rounded(.up) * step, low + step)
    }
}
