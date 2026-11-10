#if canImport(UIKit) && !os(watchOS) && !NO_SWIFT_CHARTS
    import ChartEngine
    import EngineChartCore
    import SwiftUI

    /// Ten years of steps as Health shows them, for ChartEngineLab's "engine-steps": a scope picked from
    /// day, week, month, six months and year, each drawn at its own grain (a day's hours, a week's or a
    /// month's days, half a year's weeks, a year's months, the last two as daily averages), and over the
    /// chart the shown stretch's total or daily average and its dates, kept up as it scrolls. Changing the
    /// scope opens after what was shown and switches charts as Health's does.
    struct ChartEngineScopes: View {
        enum Scope: String, CaseIterable, Identifiable {
            case day = "D", week = "W", month = "M", halfYear = "6M", year = "Y"
            var id: String { rawValue }

            static let dayLength = 86_400.0

            /// How much shows at once, in seconds: Health's spans (HKGraphZoomLevelConfiguration
            /// `_axisSpanDateComponentsWithTimeScope:`), a day, 7 days, 31 days, 26 weeks, a year.
            var visible: Double {
                switch self {
                case .day: Self.dayLength
                case .week: 7 * Self.dayLength
                case .month: 31 * Self.dayLength
                case .halfYear: 182 * Self.dayLength
                case .year: 365 * Self.dayLength
                }
            }

            /// A bar's width, and what a swipe settles on: one step finer than the scope.
            var slot: Double {
                switch self {
                case .day: 3_600
                case .week, .month: Self.dayLength
                case .halfYear: 7 * Self.dayLength
                case .year: 30.44 * Self.dayLength
                }
            }

            /// What a bar stands for: an hour, a day, a week, a month.
            var granularity: Calendar.Component {
                switch self {
                case .day: .hour
                case .week, .month: .day
                case .halfYear: .weekOfYear
                case .year: .month
                }
            }

            var snap: Calendar.Component {
                switch self {
                case .day: .hour
                case .week, .month: .day
                case .halfYear: .weekOfYear
                case .year: .month
                }
            }
        }

        /// Ten years of steps, made once off the main thread, given out as `health_metrics` gives them: a
        /// stretch at a time at an hour's, a day's, a week's or a month's grain, totals for each, at most
        /// 500 periods an answer, after a moment's wait.
        struct History: Sendable {
            let hours: SeriesColumns
            let days: SeriesColumns
            /// How long an answer takes.
            static let wait = Duration.milliseconds(60)

            var earliest: Double { days.x.first ?? 0 }
            var latest: Double { hours.x.last ?? 0 }

            /// Each period's total from `from` to `to`.
            func metrics(from: Double, to: Double, granularity: Calendar.Component) async throws -> SeriesColumns {
                try await Task.sleep(for: Self.wait)
                let calendar = Calendar.current
                let source = granularity == .hour ? hours : days
                let points = source.lowerBound(from)..<source.lowerBound(to)
                guard granularity == .weekOfYear || granularity == .month else {
                    guard points.count <= 500 else { throw CancellationError() }
                    return SeriesColumns(x: Array(source.x[points]), y: Array(source.y[points]))
                }
                var x: [Double] = []
                var y: [Double] = []
                for index in points {
                    let day = Date(timeIntervalSince1970: source.x[index])
                    let period = calendar.dateInterval(of: granularity, for: day)!
                    let start = period.start.timeIntervalSince1970
                    if x.last != start {
                        x.append(start)
                        y.append(0)
                    }
                    y[y.count - 1] += source.y[index]
                }
                guard x.count <= 500 else { throw CancellationError() }
                return SeriesColumns(x: x, y: y)
            }

            /// The days in the period starting at `start` that have steps.
            func days(in start: Double, _ granularity: Calendar.Component) -> Double {
                let calendar = Calendar.current
                let first = Date(timeIntervalSince1970: start)
                guard let period = calendar.dateInterval(of: granularity, for: first) else { return 1 }
                let from = max(period.start.timeIntervalSince1970, earliest)
                let to = min(period.end.timeIntervalSince1970, latest + 1)
                return max(((to - from) / Scope.dayLength).rounded(), 1)
            }

            /// Where a chart at the scope gets its steps: by the hour for a day, by the day for a week or
            /// a month, by the week for half a year and by the month for a year, as Health draws them, the
            /// last two as daily averages.
            func source(_ scope: Scope) -> EngineChartView.Source {
                let granularity = scope.granularity
                let plan = BlockPlan(granularity: granularity, latest: Date(timeIntervalSince1970: latest))
                return EngineChartView.Source(
                    plan: plan, earliest: earliest,
                    load: .points { [self] from, to in
                        let totals = try await metrics(from: from, to: to, granularity: granularity)
                        guard scope == .halfYear || scope == .year else { return totals }
                        let averages = zip(totals.x, totals.y).map { ($1 / days(in: $0, granularity)).rounded() }
                        return SeriesColumns(x: totals.x, y: averages)
                    }
                )
            }

            static func make() -> History {
                let calendar = Calendar.current
                let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_604_188_800))
                var state: UInt64 = 0x9E37_79B9_7F4A_7C15
                func noise() -> Double {
                    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    return Double(Int64(bitPattern: state >> 1) % 2001) / 1000
                }
                // Most steps by day, few at night, a walk now and then.
                let shape: [Double] = (0..<24).map { hour in
                    hour < 7 ? 0.02 : hour < 9 ? 1.2 : hour < 12 ? 0.8 : hour < 14 ? 1.1 : hour < 18 ? 0.7 : hour < 21 ? 1.0 : 0.3
                }
                var hourX: [Double] = []
                var hourY: [Double] = []
                var dayX: [Double] = []
                var dayY: [Double] = []
                var daily = 8_000.0
                for day in 0..<3_650 {
                    let date = calendar.date(byAdding: .day, value: day, to: start)!
                    daily = max(800, daily * 0.6 + 3_200 + noise() * 2_500)
                    let weights = shape.map { $0 * (0.5 + noise() / 2) }
                    let sum = weights.reduce(0, +)
                    for hour in 0..<24 {
                        hourX.append(date.timeIntervalSince1970 + Double(hour) * 3_600)
                        hourY.append((daily * weights[hour] / sum).rounded())
                    }
                    dayX.append(date.timeIntervalSince1970)
                    dayY.append(hourY.suffix(24).reduce(0, +))
                }
                return History(hours: SeriesColumns(x: hourX, y: hourY), days: SeriesColumns(x: dayX, y: dayY))
            }
        }

        /// What the summary over the chart says, kept apart so its changes as the chart scrolls redraw it
        /// alone.
        @MainActor @Observable final class Summary {
            var title = ""
            var value = ""
            var dates = ""
            /// What's shown, which a new scope opens after.
            var shown: (from: Double, to: Double, latest: Bool)?

            /// The shown stretch's total for a day, else its daily average: over the days loaded for a week
            /// or a month, over the days in the weeks or months loaded for longer.
            func show(_ scope: Scope, _ chart: EngineChartView.Shown, history: History) {
                let (from, to) = (chart.from, chart.to)
                shown = (from, to, chart.latest)
                // Kept as it was until what's shown has come, rather than a moment's zero.
                guard chart.complete else { return }
                let day = scope == .day
                let figure: Double =
                    switch scope {
                    case .day: chart.y.reduce(0, +)
                    case .week, .month: chart.y.reduce(0, +) / Double(max(chart.y.count, 1))
                    case .halfYear, .year:
                        zip(chart.x, chart.y).reduce(0) { $0 + $1.1 * history.days(in: $1.0, scope.granularity) }
                            / max(chart.x.reduce(0) { $0 + history.days(in: $1, scope.granularity) }, 1)
                    }
                title = day ? "TOTAL" : "DAILY AVERAGE"  // a lab's, in English
                value = figure.formatted(.number.precision(.fractionLength(0)))
                let first = Date(timeIntervalSince1970: from)
                let last = Date(timeIntervalSince1970: to - 1)
                let calendar = Calendar.current
                // The year once at the end, on both ends where they're in different years.
                let start: Date.FormatStyle =
                    calendar.component(.year, from: first) == calendar.component(.year, from: last)
                    ? .dateTime.month(.abbreviated).day() : .dateTime.year().month(.abbreviated).day()
                dates =
                    day
                    ? first.formatted(.dateTime.year().month(.abbreviated).day())
                    : "\(first.formatted(start)) – \(last.formatted(.dateTime.year().month(.abbreviated).day()))"
            }
        }

        @State private var history: History?
        @State private var scope = Scope.month
        @State private var summary = Summary()
        /// Where the chart for the scope now opens.
        @State private var opening: Double?

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                // The new scope's chart opens after what this one shows.
                let picked = Binding(
                    get: { scope },
                    set: { new in
                        if let shown = summary.shown, let recent = history?.latest {
                            let grain = new.granularity
                            let anchor = ScopeChange.anchor(after: shown, grain: grain, mostRecent: recent)
                            opening = ScopeChange.opening(
                                at: anchor, grain: grain, periods: ScopeChange.periods(in: new.visible, grain: grain)
                            )
                        }
                        let start = Lab.started()
                        scope = new
                        Lab.mark("scope \(new.rawValue)")
                        DispatchQueue.main.async { Lab.note("switch", since: start) }
                    }
                )
                Picker("Scope", selection: picked) {
                    ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                SummaryView(summary: summary)
                ZStack {
                    if let history {
                        Chart(scope: scope, history: history, opening: opening, summary: summary)
                    }
                }
                .frame(height: 260)
                .padding(.top, 40)
                .accessibilityIdentifier("chart")
            }
            .padding(16)
            .task {
                history = await Task.detached(priority: .userInitiated) { History.make() }.value
            }
        }

        struct SummaryView: View {
            let summary: Summary

            var body: some View {
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(summary.value).font(.system(.title, design: .rounded).weight(.semibold)).monospacedDigit()
                        Text("steps").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    Text(summary.dates).font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        /// The chart at the scope, and on a change of scope Health's switch: the new chart comes in over
        /// the old one from 0.9 of its width (1.1 going to a longer scope) as the old one fades out
        /// stretched the other way, together in a quarter second.
        struct Chart: UIViewRepresentable {
            let scope: Scope
            let history: History
            let opening: Double?
            let summary: Summary

            final class Coordinator {
                var scope: Scope?
                var chart: EngineChartView?
            }

            func makeCoordinator() -> Coordinator { Coordinator() }

            func makeUIView(context: Context) -> UIView { UIView() }

            func updateUIView(_ container: UIView, context: Context) {
                let shown = context.coordinator
                guard scope != shown.scope else { return }
                shown.scope = scope
                guard shown.chart != nil else { return replace(in: container, shown) }
                // The picker's own change takes most of a frame on the main thread (9–10 ms in the
                // simulator): the new chart is made on the next turn of the run loop, a frame of its own.
                DispatchQueue.main.async {
                    guard shown.scope == scope else { return }
                    replace(in: container, shown)
                }
            }

            private func replace(in container: UIView, _ shown: Coordinator) {
                let start = Lab.started()
                let chart = EngineChartView(
                    source: history.source(scope),
                    mark: .bars(slot: scope.slot),
                    visible: scope.visible,
                    color: .systemOrange,
                    opening: opening
                )
                // Health's chart with Swift Charts' modifiers, as a page writes it: aligned to the scope's grain, y set
                // from what shows.
                chart.scrollTarget = .starts(of: scope.snap)
                chart.onShown = { [weak chart, scope, history, summary] shown in
                    summary.show(scope, shown, history: history)
                    chart?.setYDomain(ChartEngineLab.followed(shown, standing: true), animated: true)
                }
                chart.frame = container.bounds
                chart.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                container.addSubview(chart)
                Lab.note("make", since: start)
                let old = shown.chart
                shown.chart = chart
                guard let old else { return }
                old.onShown = nil
                // Toward a shorter scope the charts grow as they change; toward a longer one they shrink.
                let closer = scope.visible < old.visible
                chart.alpha = 0
                chart.transform = CGAffineTransform(scaleX: closer ? 0.9 : 1.1, y: 1)
                UIView.animate(withDuration: 0.25) {
                    chart.alpha = 1
                    chart.transform = .identity
                    old.alpha = 0
                    old.transform = CGAffineTransform(scaleX: closer ? 1.1 : 0.9, y: 1)
                } completion: { _ in
                    old.removeFromSuperview()
                }
            }
        }
    }
#endif
