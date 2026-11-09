#if canImport(UIKit) && !os(watchOS)
    public import SwiftUI
    import Charts
    import ChartEngine
    import EngineChartCore
    import QuartzCore
    import UIKit

    /// The engine's scrolling chart against Swift Charts' on the same series,
    /// for PageLab to swipe through and time (docs/chart-engine.md §8): ten
    /// years of days as bars a month at a time, or ten years of hours as a line
    /// a week at a time. The frames are written to `out` as they're shown.
    public struct ChartEngineLab: View {
        /// "engine-bars", "charts-bars", "engine-line" or "charts-line"; "engine-steps" Health's steps chart
        /// with its scopes and summary (ChartEngineScopes); "empty" draws nothing, to time the screen alone.
        let kind: String
        let out: URL?
        @State private var monitor: FrameMonitor

        public init(kind: String, out: URL?) {
            self.kind = kind
            self.out = out
            _monitor = State(initialValue: FrameMonitor(file: out?.appending(path: "frames-\(kind).json")))
        }

        static let day = 86_400.0

        /// The y domain a page sets from what it's shown to follow it as Health's charts do
        /// (HKAbstractMinimumRangeScalingRule, then the axis's labels): the shown values' lowest and highest, bars'
        /// from 0, widened evenly to `minimumSpan` (Health keeps a flat stretch from filling the chart with noise),
        /// each end rounded out to a label; nil while nothing shows.
        static func followed(
            _ shown: EngineChartView.Shown,
            standing: Bool,
            minimumSpan: Double = 0
        ) -> ClosedRange<Double>? {
            guard var low = shown.y.min(), var high = shown.y.max() else { return nil }
            if standing { (low, high) = (min(low, 0), max(high, 0)) }
            if high - low < minimumSpan {
                let widen = (minimumSpan - (high - low)) / 2
                (low, high) = (low - widen, high + widen)
            }
            let step = AxisTicks.step(low, high, count: nil)
            let bottom = (low / step).rounded(.down) * step
            return bottom...max((high / step).rounded(.up) * step, bottom + step)
        }

        /// A day's steps for ten years, or an hour's heart rate: the same each run.
        static func series(hours: Bool) -> [(date: Date, value: Double)] {
            var state: UInt64 = 0x9E37_79B9_7F4A_7C15
            let count = hours ? 87_600 : 3_650
            let step = hours ? 3_600.0 : day
            // 2020-11-01, at midnight where it's shown, so days are the reader's days.
            let start = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_604_188_800))
            var value = hours ? 70.0 : 8_000
            return (0..<count).map { index in
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let noise = Double(Int64(bitPattern: state >> 1) % 2001 - 1000) / 1000
                value = hours ? min(max(value + noise * 4, 48), 170) : max(800, value * 0.6 + 3_200 + noise * 5_000)
                return (start.addingTimeInterval(Double(index) * step), value)
            }
        }

        public var body: some View {
            if kind == "engine-steps" {
                ChartEngineScopes().onAppear { monitor.start() }
            } else {
                charts
            }
        }

        @ViewBuilder private var charts: some View {
            let hours = kind.hasSuffix("line")
            let took = Lab.started()
            let points = Self.series(hours: hours)
            let _ = Lab.note("data", since: took)
            VStack(alignment: .leading, spacing: 8) {
                Text(kind).font(.headline)
                Group {
                    if kind == "empty" {
                        // Nothing drawn: what launching and showing the screen costs by itself.
                        Color.clear
                    } else if kind.hasPrefix("engine") {
                        EngineChart(points: points, hours: hours)
                    } else {
                        SwiftChart(points: points, hours: hours)
                    }
                }
                .frame(height: 260)
                .padding(.top, 48)
                .accessibilityIdentifier("chart")
            }
            .padding(16)
            .onAppear { monitor.start() }
        }

        struct EngineChart: UIViewRepresentable {
            let points: [(date: Date, value: Double)]
            let hours: Bool

            func makeUIView(context: Context) -> EngineChartView {
                let took = Lab.started()
                defer { Lab.note("make view", since: took) }
                let series = SeriesColumns(x: points.map { $0.date.timeIntervalSince1970 }, y: points.map(\.value))
                let chart = EngineChartView(
                    series: series, mark: hours ? .line : .bars(slot: day), visible: hours ? 7 * day : 30 * day,
                    color: hours ? .systemRed : .systemOrange
                )
                // As a page writes Health's chart with Swift Charts' modifiers: aligned to days, y set from what shows.
                chart.scrollTarget = .starts(of: .day)
                chart.onShown = { [weak chart, hours] shown in
                    let domain = ChartEngineLab.followed(shown, standing: !hours, minimumSpan: hours ? 20 : 0)
                    chart?.setYDomain(domain, animated: true)
                }
                return chart
            }

            func updateUIView(_ view: EngineChartView, context: Context) {}
        }

        struct SwiftChart: View {
            let points: [(date: Date, value: Double)]
            let hours: Bool

            struct Point: Identifiable {
                let id: Int
                let date: Date
                let value: Double
            }

            var body: some View {
                let data = points.enumerated().map { Point(id: $0.offset, date: $0.element.date, value: $0.element.value) }
                let shown = hours ? 7 * day : 30 * day
                Chart {
                    if hours {
                        LinePlot(data, x: .value("Hour", \.date), y: .value("Heart rate", \.value))
                            .foregroundStyle(.red)
                    } else {
                        BarPlot(data, x: .value("Day", \.date, unit: .day), y: .value("Steps", \.value))
                            .foregroundStyle(.orange)
                    }
                }
                .chartScrollableAxes(.horizontal)
                .chartXVisibleDomain(length: shown)
                .chartScrollPosition(initialX: data.last.map { $0.date.addingTimeInterval(-shown) } ?? .now)
                .chartScrollTargetBehavior(.valueAligned(matching: DateComponents(hour: 0)))
            }
        }
    }

    /// Each frame's time from the display link, second by second: how many went
    /// by, how many came late (over one and a half frames), the longest, and
    /// the time lost to them, written out as each second ends.
    @MainActor public final class FrameMonitor: NSObject {
        let file: URL?
        private var link: CADisplayLink?
        private var last: CFTimeInterval = 0
        private var frames = 0
        private var late = 0
        private var longest = 0.0
        private var lost = 0.0
        private var written: CFTimeInterval = 0
        private var seconds: [[String: Double]] = []
        /// Each late frame: when (seconds since the monitor started) and how long.
        private var lateFrames: [[Double]] = []
        private var began: CFTimeInterval = 0

        public init(file: URL?) { self.file = file }

        public func start() {
            guard link == nil else { return }
            began = CACurrentMediaTime()
            Lab.began = began
            watchMainThread()
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        /// Each turn of the main run loop busy over 8 ms, when (seconds since start) and for how long:
        /// from waking to going back to sleep, CA's commit included.
        private var busy: [[Double]] = []

        private func watchMainThread() {
            var woke: CFTimeInterval = 0
            let observer = CFRunLoopObserverCreateWithHandler(
                nil, CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue, true, 0
            ) { [weak self] _, activity in
                let now = CACurrentMediaTime()
                if activity == .afterWaiting {
                    woke = now
                } else if woke > 0, now - woke > 0.008, let self {
                    MainActor.assumeIsolated {
                        let at = ((woke - self.began) * 100).rounded() / 100
                        self.busy.append([at, ((now - woke) * 1000).rounded()])
                    }
                }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }

        @objc private func tick(_ link: CADisplayLink) {
            let budget = link.targetTimestamp - link.timestamp
            if last > 0 {
                let interval = link.timestamp - last
                frames += 1
                if interval > budget * 1.5 {
                    late += 1
                    lost += interval - budget
                    lateFrames.append([((link.timestamp - began) * 100).rounded() / 100, (interval * 1000).rounded()])
                }
                longest = max(longest, interval)
            }
            last = link.timestamp
            if link.timestamp - written > 1 {
                written = link.timestamp
                write(budget: budget)
            }
        }

        private func write(budget: Double) {
            seconds.append([
                "frames": Double(frames), "late": Double(late), "longest_ms": (longest * 1000).rounded(),
                "lost_ms": (lost * 1000).rounded(), "budget_ms": (budget * 1000 * 10).rounded() / 10,
            ])
            (frames, late, longest, lost) = (0, 0, 0, 0)
            guard let file else { return }
            let note: [String: Any] = [
                "seconds": seconds, "late": lateFrames, "busy": busy,
                "slowest_ms": Lab.slowest.mapValues { ($0 * 10).rounded() / 10 }, "counts": Lab.counts, "marks": Lab.marks,
            ]
            try? JSONSerialization.data(withJSONObject: note, options: .sortedKeys).write(to: file)  // a lab's note
        }
    }
#endif
