public import Foundation

/// Where a time chart opens when how much it shows changes, as Health's does (docs/chart-engine.md §1.2):
/// first the moment it opens at, then the stretch around it, by the grain it's drawn at — an hour's
/// points for a day, a day's for a week or a month, a week's for half a year, a month's for a year.
public enum ScopeChange {
    /// The moment to open at after `shown` (HKInteractiveChartViewController
    /// `makeAnchorDateFromPreviousAnchorDate:…`): the most recent data where the latest stretch showed,
    /// else where `shown` ended — going to a day's hours, the day before where that's midnight — never
    /// past the most recent data.
    public static func anchor(
        after shown: (from: Double, to: Double, latest: Bool), grain: Calendar.Component, mostRecent: Double,
        calendar: Calendar = .current
    ) -> Double {
        guard !shown.latest else { return mostRecent }
        var anchor = Date(timeIntervalSince1970: shown.to)
        if grain == .hour, calendar.startOfDay(for: anchor) == anchor {
            anchor = calendar.date(byAdding: .day, value: -1, to: anchor) ?? anchor
        }
        return min(anchor.timeIntervalSince1970, mostRecent)
    }

    /// Where the stretch `periods` periods long starts around `anchor` (HKGraphZoomLevelConfiguration
    /// `_findVisibleRangeForTimeScope:…`): a day's hours from the anchor's hour; otherwise ending where
    /// the period the anchor is in ends — its day, week or month — and as many periods back.
    public static func opening(
        at anchor: Double, grain: Calendar.Component, periods: Int, calendar: Calendar = .current
    ) -> Double {
        let date = Date(timeIntervalSince1970: anchor)
        guard let period = calendar.dateInterval(of: grain, for: date) else { return anchor }
        if grain == .hour { return period.start.timeIntervalSince1970 }
        let start = calendar.date(byAdding: grain, value: -periods, to: period.end) ?? period.start
        return start.timeIntervalSince1970
    }

    /// How many periods of a grain `visible` seconds hold: 24 hours, 7 or 31 days, 26 weeks, 12 months.
    public static func periods(in visible: Double, grain: Calendar.Component) -> Int {
        let length: Double =
            switch grain {
            case .hour: 3_600
            case .day: 86_400
            case .weekOfYear: 7 * 86_400
            default: 30.44 * 86_400
            }
        return max(Int((visible / length).rounded()), 1)
    }
}
