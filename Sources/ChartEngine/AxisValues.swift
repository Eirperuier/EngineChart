public import Foundation

/// Where an axis puts its marks, as Swift Charts' `AxisMarkValues` says it (docs/chart-engine.md §9.3):
/// chosen for what's shown, every so many calendar units or so much of a number, or the values written.
public enum AxisValues: Sendable, Equatable {
    /// `.automatic(desiredCount:)`: round numbers, or calendar units, about that many over what's shown.
    case automatic(desiredCount: Int?)
    /// `.stride(by: .day, count: 2)`.
    case stride(Calendar.Component, count: Int)
    /// `.stride(by: 5000)`.
    case step(Double)
    /// `values: [0, 100, 200]`.
    case listed([Double])

    /// Swift Charts' automatic marks on a date axis are about this many; a number axis's are
    /// `AxisTicks.automatic`'s.
    static let dateCount = 4

    /// The values on a number axis from `low` to `high`; where `rounded`, a scale rounded out to them from what's plotted,
    /// as many as that rounding took (`AxisTicks.roundedStep`; macOS 27, measured: marks to 23 in 2 read 0 and 25, a
    /// domain of 0 to 25 written 0 and 20).
    public func numbers(_ low: Double, _ high: Double, rounded: Bool = false) -> [Double] {
        switch self {
        case .automatic(let count?) where rounded:
            let step = AxisTicks.roundedStep(low, high, count: count)
            let first = ((low - abs(low) * 1e-9) / step).rounded(.up)
            return Swift.stride(from: first * step, through: high + step / 1000, by: step).map { $0 }
        case .automatic(let count):
            return AxisTicks.nice(low, high, count: count).filter { $0 <= high + 1e-9 }
        case .step(let step) where step > 0:
            let first = (low / step).rounded(.up)
            return Swift.stride(from: first * step, through: high + step / 1000, by: step).map { $0 }
        case .listed(let values):
            return values.filter { $0 >= low && $0 <= high }
        case .step, .stride:
            return []
        }
    }

    /// The values on a time axis (seconds since 1970) from `start` up to `end`, for a chart that shows
    /// `visible` seconds at once.
    /// Days and weeks a stride of several counts from `anchor`'s, as Swift Charts counts from where its
    /// x starts; without one, from 1970's.
    public func dates(
        from start: Double, to end: Double, visible: Double, anchor: Double? = nil, calendar: Calendar = .current
    ) -> [Double] {
        switch self {
        case .automatic(let count):
            let (unit, every) = Self.stride(
                showing: visible,
                from: anchor ?? start,
                count: count ?? Self.dateCount,
                calendar: calendar
            )
            return Self.dates(from: start, to: end, unit: unit, count: every, anchor: anchor, calendar: calendar)
        case .stride(let unit, let count):
            return Self.dates(from: start, to: end, unit: unit, count: max(count, 1), anchor: anchor, calendar: calendar)
        case .step(let step):
            return AxisValues.step(step).numbers(start, end).filter { $0 < end }
        case .listed(let values):
            // Written ones up to and with the end: one there is labeled where its label fits, aligned or anchored by its
            // end (iOS 27, measured: [start, middle, end] with `preset: .aligned` or `anchor: .topTrailing` labels all
            // three; with neither the end's label runs past the chart and is left out).
            return values.filter { $0 >= start && $0 <= end }
        }
    }

    /// The calendar unit and count automatic marks step by: the one that puts nearest `count` over
    /// what's shown.
    public static func stride(
        showing visible: Double,
        from start: Double = 0,
        count: Int,
        calendar: Calendar = .current
    ) -> (Calendar.Component, Int) {
        // Swift Charts' strides (iOS 27, measured): no 2 hours (6 hours mark 12 AM and 3 AM).
        let steps: [(Calendar.Component, Int, Double)] = [
            (.minute, 1, 60), (.minute, 5, 300), (.minute, 15, 900), (.minute, 30, 1800),
            (.hour, 1, 3600), (.hour, 3, 10_800), (.hour, 6, 21_600), (.hour, 12, 43_200),
            (.day, 1, 86_400), (.day, 2, 172_800), (.weekOfYear, 1, 604_800), (.weekOfYear, 2, 1_209_600),
            (.month, 1, 2_629_746), (.month, 2, 5_259_492), (.month, 3, 7_889_238), (.month, 6, 15_778_476),
            (.year, 1, 31_556_952), (.year, 2, 63_113_904), (.year, 5, 157_784_760), (.year, 10, 315_569_520),
        ]
        // The one whose marks over what's shown from where x starts, both ends counted, number nearest `count`; of
        // two as near, the finer (iOS 27, measured: 5 days by twos, 3, not by days, 6; 12 days weeks, 2, not twos,
        // 7; 75 days fortnights, 5, not months, 3; 12 months quarters, 5, not halves, 3).
        var best: (unit: Calendar.Component, every: Int, off: Int)?
        for (unit, every, length) in steps where visible / length < 64 {
            let marks = dates(
                from: start,
                to: start + visible + 1,
                unit: unit,
                count: every,
                anchor: start,
                calendar: calendar
            )
            let off = abs(marks.count - count)
            if best.map({ off < $0.off }) ?? true { best = (unit, every, off) }
        }
        return best.map { ($0.unit, $0.every) } ?? (.year, 10)
    }

    /// Each `count` of `unit` from `start` up to `end`, starting with the unit's own starts (midnight, the
    /// first of a month) and counted in step with the larger unit (every 6 hours from midnight, every
    /// 3 months from January), days and weeks in step with `anchor`'s day, else 1970's.
    static func dates(
        from start: Double, to end: Double, unit: Calendar.Component, count: Int, anchor: Double? = nil, calendar: Calendar
    ) -> [Double] {
        guard end > start, var date = calendar.dateInterval(of: unit, for: Date(timeIntervalSince1970: start))?.start
        else { return [] }
        // Days and months several at a time from where x starts; fortnights from 1970's, whatever the start (iOS 27,
        // measured: Oct 11, Oct 25, Nov 8 from October and from Halloween alike).
        let reference = calendar.startOfDay(for: Date(timeIntervalSince1970: unit == .weekOfYear ? 0 : anchor ?? 0))
        func onStep(_ date: Date) -> Bool {
            guard count > 1 else { return true }
            let index: Int
            switch unit {
            case .month: index = (calendar.dateComponents([.month], from: reference, to: date).month ?? 0)
            case .day, .weekOfYear:
                let days = calendar.dateComponents([.day], from: reference, to: date).day ?? 0
                index = unit == .day ? days : Int((Double(days) / 7).rounded(.down))
            case .hour where anchor != nil, .minute where anchor != nil:
                // Hours and minutes several at a time from where x starts too (iOS 27, measured: 2 hours from 3:00
                // mark 3:00, 5:00, 7:00, not 4:00).
                let from = calendar.dateInterval(of: unit, for: Date(timeIntervalSince1970: anchor ?? 0))?.start ?? date
                index = calendar.dateComponents([unit], from: from, to: date).value(for: unit) ?? 0
            default: index = calendar.component(unit, from: date)
            }
            return index % count == 0
        }
        var values: [Double] = []
        // At most a few thousand: a stride far finer than what's asked for would draw nothing anyone sees.
        // The end too where one falls on it, as Swift Charts' (macOS 27, measured: a week of day bars, Oct 4 to 11, marks
        // Oct 11 by days and by weeks).
        while date.timeIntervalSince1970 <= end, values.count < 4096 {
            if date.timeIntervalSince1970 >= start, onStep(date) { values.append(date.timeIntervalSince1970) }
            guard let next = calendar.date(byAdding: unit, value: 1, to: date), next > date else { break }
            date = next
        }
        return values
    }
}
