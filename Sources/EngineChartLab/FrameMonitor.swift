#if canImport(UIKit) && !os(watchOS)
    import EngineChartCore
    public import Foundation
    import QuartzCore
    import UIKit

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

        /// Each second's line also written to the console (`FRAMES {…}`): on a phone, where the file is the app's.
        let console: Bool

        public init(file: URL?, console: Bool = false) {
            self.file = file
            self.console = console
        }

        public func start() {
            guard link == nil else { return }
            began = CACurrentMediaTime()
            Lab.began = began
            watchMainThread()
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            // At the screen's fastest: on a ProMotion phone each frame has 8 ms, not 16.
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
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
            if console, let last = seconds.last, let line = try? JSONSerialization.data(withJSONObject: last, options: .sortedKeys) {
                print("FRAMES", String(decoding: line, as: UTF8.self), "busy", busy.filter { $0[0] > Double(seconds.count - 1) }.map { $0[1] })
            }
            (frames, late, longest, lost) = (0, 0, 0, 0)
            guard let file else { return }
            let note: [String: Any] = [
                "seconds": seconds, "late": lateFrames, "busy": busy, "began": began,
                "slowest_ms": Lab.slowest.mapValues { ($0 * 10).rounded() / 10 }, "counts": Lab.counts, "marks": Lab.marks,
            ]
            try? JSONSerialization.data(withJSONObject: note, options: .sortedKeys).write(to: file)  // a lab's note
        }
    }
#endif
