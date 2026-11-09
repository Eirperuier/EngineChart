public import Foundation

/// The blocks a series loads in as it scrolls (docs/chart-engine.md §5), by the calendar from its
/// newest period back: an hour's points a week at a time, a day's three months, a week's 52 weeks, a
/// month's 60 months, each well inside the 500 periods one `health_metrics` answer gives. Block 0 ends
/// where the period after the latest starts; block 1 is the one before it, and so on back.
public struct BlockPlan: Sendable {
    /// What a point stands for: `.hour`, `.day`, `.weekOfYear` or `.month`.
    public let granularity: Calendar.Component
    /// Where block 0 ends, seconds since 1970: the start of the period after the latest.
    public let end: Double
    private let step: (component: Calendar.Component, count: Int)
    private let calendar: Calendar
    private let origin: Date

    public init(granularity: Calendar.Component, latest: Date, calendar: Calendar = .current) {
        self.granularity = granularity
        self.calendar = calendar
        step =
            switch granularity {
            case .hour: (.day, 7)
            case .day: (.month, 3)
            case .weekOfYear: (.weekOfYear, 52)
            default: (.month, 60)
            }
        origin = calendar.dateInterval(of: granularity, for: latest)?.end ?? latest
        end = origin.timeIntervalSince1970
    }

    /// Where block `index` starts and ends, seconds since 1970.
    public func range(_ index: Int) -> (start: Double, end: Double) {
        (edge(index + 1), edge(index))
    }

    /// Block `index`'s end: `index` steps back from the origin, each worked from the origin, so a
    /// block's start is the next one's end exactly.
    private func edge(_ index: Int) -> Double {
        (calendar.date(byAdding: step.component, value: -index * step.count, to: origin) ?? origin)
            .timeIntervalSince1970
    }

    /// The block a moment is in; block 0 for one at or past the end.
    public func block(containing moment: Double) -> Int {
        guard moment < end else { return 0 }
        let (first, last) = range(0)
        var index = max(Int(((end - moment) / (last - first)).rounded(.down)), 0)
        while edge(index + 1) > moment { index += 1 }
        while index > 0, edge(index) <= moment { index -= 1 }
        return index
    }

    /// The blocks a stretch from `start` to `end` reaches into, newest first.
    public func blocks(from start: Double, to end: Double) -> ClosedRange<Int> {
        let newest = block(containing: max(end - 1, start))
        return newest...max(block(containing: start), newest)
    }
}
