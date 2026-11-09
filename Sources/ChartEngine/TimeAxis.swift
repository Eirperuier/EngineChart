public import Foundation

/// A time axis's labels as Health writes them under its charts, by how much
/// shows at once: a day's hours every six ("0", "6", "12", "18"), a week's
/// days by weekday ("Mon"), a month's weeks by their first day's date ("3"),
/// half a year's months by name ("Mar"), a year's by their first letter
/// ("M"), longer by year. Each label stands at the start of its period, where
/// a gridline runs up.
public enum TimeAxis {
    public struct Label: Sendable, Equatable {
        /// Seconds since 1970, where the period starts.
        public var x: Double
        public var text: String
    }

    enum Unit {
        case hours(Int), day, week, month, monthLetter, year
    }

    static func unit(showing seconds: Double) -> Unit {
        let day = 86_400.0
        if seconds <= day * 1.5 { return .hours(6) }
        if seconds <= day * 8 { return .day }
        if seconds <= day * 35 { return .week }
        if seconds <= day * 200 { return .month }
        if seconds <= day * 400 { return .monthLetter }
        return .year
    }

    /// The labels whose periods start from `start` to `end`, for a chart that
    /// shows `visible` seconds at once.
    public static func labels(
        from start: Double, to end: Double, visible: Double, calendar: Calendar = .current, locale: Locale = .current
    ) -> [Label] {
        let unit = unit(showing: visible)
        let component: Calendar.Component
        let stride: Int
        switch unit {
        case .hours(let every): (component, stride) = (.hour, every)
        case .day: (component, stride) = (.day, 1)
        case .week: (component, stride) = (.weekOfYear, 1)
        case .month, .monthLetter: (component, stride) = (.month, 1)
        case .year: (component, stride) = (.year, 1)
        }
        let first = Date(timeIntervalSince1970: start)
        guard var date = calendar.dateInterval(of: component == .hour ? .day : component, for: first)?.start else {
            return []
        }
        var labels: [Label] = []
        let text = formatter(unit, calendar: calendar, locale: locale)
        while date.timeIntervalSince1970 < end {
            if date.timeIntervalSince1970 >= start {
                let hour = calendar.component(.hour, from: date)
                if case .hours(let every) = unit, hour % every != 0 {
                    // Off the six-hour marks after a time change: on to the next.
                } else {
                    labels.append(Label(x: date.timeIntervalSince1970, text: text(date)))
                }
            }
            guard let next = calendar.date(byAdding: component, value: stride, to: date) else { break }
            date = next
        }
        return labels
    }

    static func formatter(_ unit: Unit, calendar: Calendar, locale: Locale) -> (Date) -> String {
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        switch unit {
        case .hours: return { date in String(calendar.component(.hour, from: date)) }
        case .day: style = style.weekday(.abbreviated)
        case .week: style = style.day()
        case .month: style = style.month(.abbreviated)
        case .monthLetter: style = style.month(.narrow)
        case .year: style = style.year()
        }
        return { date in date.formatted(style) }
    }
}
