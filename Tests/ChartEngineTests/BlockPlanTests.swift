import Foundation
import Testing

@testable import ChartEngine

@Suite struct BlockPlanTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!  // with summer time
        calendar.firstWeekday = 2
        return calendar
    }()
    /// 2030-10-29 15:20 in Berlin.
    static let latest = Date(timeIntervalSince1970: 1_919_600_400)

    /// Blocks follow each other without gap or overlap, each one on its periods' edges and within an
    /// answer's 500 periods, and every moment is in the block it's said to be in.
    @Test(arguments: [Calendar.Component.hour, .day, .weekOfYear, .month])
    func blocksTileTheCalendar(granularity: Calendar.Component) {
        let calendar = Self.calendar
        let plan = BlockPlan(granularity: granularity, latest: Self.latest, calendar: calendar)
        let unit = granularity
        #expect(calendar.dateInterval(of: unit, for: Self.latest)?.end.timeIntervalSince1970 == plan.end)
        for index in 0..<40 {
            let (start, end) = plan.range(index)
            #expect(plan.range(index + 1).end == start)
            let first = Date(timeIntervalSince1970: start)
            #expect(calendar.dateInterval(of: unit, for: first)?.start == first)
            var periods = 0
            var date = first
            while date.timeIntervalSince1970 < end {
                date = calendar.date(byAdding: unit, value: 1, to: date)!
                periods += 1
            }
            #expect(periods <= 500)
            for moment in [start, (start + end) / 2, end - 1] {
                #expect(plan.block(containing: moment) == index)
            }
        }
    }

    @Test func aStretchReachesTheBlocksItTouches() {
        let plan = BlockPlan(granularity: .day, latest: Self.latest, calendar: Self.calendar)
        let (start, end) = plan.range(3)
        #expect(plan.blocks(from: start, to: end) == 3...3)
        #expect(plan.blocks(from: start - 86_400, to: start + 86_400) == 3...4)
        #expect(plan.blocks(from: plan.end - 86_400, to: plan.end + 86_400) == 0...0)
    }
}
