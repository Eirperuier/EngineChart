import Foundation
import Testing

@testable import ChartEngine

@Suite struct ScopeChangeTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        calendar.firstWeekday = 2
        return calendar
    }()

    func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Double {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!.timeIntervalSince1970
    }

    /// Opens after a stretch that ended at `to`, at the grain and length given; where it starts.
    func next(after to: Double, _ grain: Calendar.Component, _ visible: Double, latest: Bool = false) -> Double {
        let anchor = ScopeChange.anchor(
            after: (to - visible, to, latest), grain: grain, mostRecent: at(2030, 10, 29, 23), calendar: Self.calendar
        )
        let periods = ScopeChange.periods(in: visible, grain: grain)
        return ScopeChange.opening(at: anchor, grain: grain, periods: periods, calendar: Self.calendar)
    }

    /// Health's steps from a month scrolled back to Aug 9 – Sep 8, 2030, then week, six months, year,
    /// day and month again, as the lab's screenshots showed them.
    @Test func scopesFollowEachOtherAsHealthsDo() {
        let day = 86_400.0
        let week = next(after: at(2030, 9, 9), .day, 7 * day)
        #expect(week == at(2030, 9, 3))
        let half = next(after: week + 7 * day, .weekOfYear, 182 * day)
        #expect(half == at(2030, 3, 18))
        let year = next(after: at(2030, 9, 16), .month, 365 * day)
        #expect(year == at(2029, 10, 1))
        let today = next(after: at(2030, 10, 1), .hour, day)
        #expect(today == at(2030, 9, 30))
        let month = next(after: at(2030, 10, 1), .day, 31 * day)
        #expect(month == at(2030, 9, 1))
    }

    @Test func theLatestOpensOnTheMostRecent() {
        let start = next(after: at(2030, 10, 30), .day, 7 * 86_400, latest: true)
        #expect(start == at(2030, 10, 23))
    }
}
