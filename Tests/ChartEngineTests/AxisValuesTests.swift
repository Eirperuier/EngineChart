import Foundation
import Testing

@testable import ChartEngine

@Suite struct AxisValuesTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// Automatic numbers are round ones over the range; a step its multiples; listed ones those inside.
    @Test func numbers() {
        #expect(AxisValues.automatic(desiredCount: nil).numbers(0, 15_000) == [0, 5000, 10_000, 15_000])
        #expect(AxisValues.step(100).numbers(50, 320) == [100, 200, 300])
        #expect(AxisValues.listed([0, 100, 200]).numbers(0, 150) == [0, 100])
    }

    /// Swift Charts' own steps, as iOS 27 draws them for a scale from 0 to each high, on y or x.
    @Test func automaticNumbers() {
        let measured: [(Double, Double, Double)] = [
            (1, 0.5, 1), (2, 0.5, 2), (3, 1, 3), (5, 2, 6), (7, 2, 8), (10, 5, 10), (12, 5, 15), (15, 5, 15),
            (20, 5, 20), (30, 10, 30), (40, 10, 40), (45, 20, 60), (49, 20, 60), (60, 20, 60), (65, 25, 75), (71, 25, 75),
            (80, 20, 80), (90, 25, 100), (100, 25, 100), (110, 50, 150), (140, 50, 150), (160, 50, 200),
            (200, 50, 200), (230, 100, 300), (260, 100, 300), (15_000, 5000, 15_000),
        ]
        // A range reaching a hair past its round end, as a chart's last tile asks, keeps the step.
        #expect(AxisTicks.automatic(0, 7500.0075) == 2500)
        for (high, step, top) in measured {
            #expect(AxisTicks.automatic(0, high) == step, "\(high)")
            #expect(AxisTicks.top(0, high, count: nil) == top, "\(high)")
        }
    }

    /// As many as asked for, as Swift Charts takes them (macOS 27, measured): over a domain written, the round step whose
    /// marks inside it number nearest the count, the finer of two as near; over what's plotted, the one whose marks
    /// number nearest once the scale's rounded out to them, the marks those it was rounded to.
    @Test func countedNumbers() {
        let written: [(count: Int, top: Double, marks: [Double])] = [
            (2, 10_000, [0, 10_000]), (2, 4, [0, 2, 4]), (2, 40, [0, 25]), (2, 2500, [0, 2000]),
            (3, 75, [0, 20, 40, 60]), (3, 8, [0, 5]), (4, 1, [0, 0.5, 1]), (5, 12, [0, 2, 4, 6, 8, 10, 12]),
        ]
        for (count, top, marks) in written {
            #expect(AxisValues.automatic(desiredCount: count).numbers(0, top) == marks, "\(count) \(top)")
        }
        let plotted: [(count: Int, most: Double, marks: [Double])] = [
            (2, 3, [0, 5]), (2, 23, [0, 25]), (3, 3, [0, 2, 4]), (3, 23, [0, 20, 40]), (4, 7, [0, 2, 4, 6, 8]),
            (4, 9, [0, 5, 10]), (5, 12_500, [0, 2500, 5000, 7500, 10_000, 12_500]),
        ]
        for (count, most, marks) in plotted {
            let step = AxisTicks.roundedStep(0, most, count: count)
            let top = max((most / step).rounded(.up) * step, step)
            #expect(
                AxisValues.automatic(desiredCount: count).numbers(0, top, rounded: true) == marks,
                "\(count) \(most)"
            )
        }
    }

    /// Every other day goes in step with 1970's days; every 6 hours from midnight. The end too where one falls on it,
    /// as Swift Charts marks it (macOS 27, measured: a week of day bars, Oct 4 to 11, marks Oct 11).
    @Test func calendarStrides() {
        let day = 86_400.0
        let days = AxisValues.stride(.day, count: 2).dates(from: day * 3 + 5, to: day * 9, visible: day * 7, calendar: calendar)
        #expect(days == [day * 4, day * 6, day * 8])
        // Counted from where x starts, as Swift Charts counts them.
        let anchored = AxisValues.stride(.day, count: 2)
            .dates(from: day * 3 + 5, to: day * 9, visible: day * 7, anchor: day * 3 + 5, calendar: calendar)
        #expect(anchored == [day * 5, day * 7, day * 9])
        let hours = AxisValues.stride(.hour, count: 6).dates(from: 1, to: day, visible: day, calendar: calendar)
        #expect(hours == [6, 12, 18, 24].map { $0 * 3600.0 })
        // Hours too from where x starts (iOS 27, measured: 2 hours from 3:00 mark 3:00, 5:00, 7:00, 9:00).
        let fromThree = AxisValues.stride(.hour, count: 2)
            .dates(from: 3 * 3600, to: 10 * 3600, visible: 7 * 3600, anchor: 3 * 3600, calendar: calendar)
        #expect(fromThree == [3, 5, 7, 9].map { $0 * 3600.0 })
    }

    /// Automatic dates step by the unit that puts nearest four over what's shown.
    @Test func automaticDates() {
        #expect(AxisValues.stride(showing: 7 * 86_400, count: 4) == (.day, 2))
        #expect(AxisValues.stride(showing: 86_400, count: 4) == (.hour, 6))
        #expect(AxisValues.stride(showing: 31 * 86_400, count: 4) == (.weekOfYear, 1))
        #expect(AxisValues.stride(showing: 365 * 86_400, count: 4) == (.month, 3))
    }

    /// As Swift Charts picks it over days, hours and months from a Halloween midnight in Los Angeles (iOS 27, measured):
    /// the stride whose marks, both ends counted, number nearest 4, the finer of two as near.
    @Test func automaticDatesAsSwiftChartsPicks() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let halloween = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 31)))
        let october = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 1)))
        let start = halloween.timeIntervalSince1970
        let pick = { (span: Double, from: Double) in
            AxisValues.stride(showing: span, from: from, count: 4, calendar: calendar)
        }
        let days: [(Int, Calendar.Component, Int)] = [
            (2, .hour, 12), (3, .day, 1), (4, .day, 1), (5, .day, 2), (6, .day, 2), (8, .day, 2), (10, .day, 2),
            (12, .weekOfYear, 1), (14, .weekOfYear, 1), (35, .weekOfYear, 1), (45, .weekOfYear, 2),
            (60, .weekOfYear, 2), (75, .weekOfYear, 2), (90, .month, 1),
        ]
        // Whole days by the calendar: the first of November is 25 hours long here.
        for (count, unit, every) in days {
            let end = try #require(calendar.date(byAdding: .day, value: count, to: halloween)).timeIntervalSince1970
            #expect(pick(end - start, start) == (unit, every), "\(count) days")
        }
        let hours: [(Int, Calendar.Component, Int)] = [
            (2, .minute, 30), (4, .hour, 1), (6, .hour, 3), (8, .hour, 3), (12, .hour, 3), (18, .hour, 6),
        ]
        for (count, unit, every) in hours {
            #expect(pick(Double(count) * 3600, start) == (unit, every), "\(count) hours")
        }
        let months: [(Int, Calendar.Component, Int)] = [
            (3, .month, 1), (5, .month, 2), (8, .month, 2), (12, .month, 3), (24, .month, 6), (36, .year, 1),
        ]
        for (count, unit, every) in months {
            let end = try #require(calendar.date(byAdding: .month, value: count, to: october)).timeIntervalSince1970
            #expect(pick(end - october.timeIntervalSince1970, october.timeIntervalSince1970) == (unit, every))
        }
        // Several days or months at a time from where x starts; fortnights from 1970's.
        let day = { (value: Double) in calendar.component(.day, from: Date(timeIntervalSince1970: value)) }
        let twos = AxisValues.dates(
            from: start,
            to: start + 5 * 86_400,
            unit: .day,
            count: 2,
            anchor: start,
            calendar: calendar
        )
        #expect(twos.map(day) == [31, 2, 4])
        let fortnights = AxisValues.dates(
            from: start,
            to: start + 45 * 86_400,
            unit: .weekOfYear,
            count: 2,
            anchor: start,
            calendar: calendar
        )
        #expect(fortnights.map(day) == [8, 22, 6])
    }
}
