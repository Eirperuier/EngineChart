#if canImport(SwiftUI)
    package import Foundation

    /// `.chartScrollTargetBehavior(.valueAligned(…))` along x: where scrolling rests, a multiple of `unit` or a date
    /// matching `matching`, and where a swipe goes past, a page or the next `major`.
    package struct ChartScrollTarget: Equatable {
        package enum Step: Equatable {
            case unit(Double)
            case matching(DateComponents)
        }
        package var step: Step
        /// Nil: the next step; `page`: a screen's worth; else the next larger step.
        package var major: Step?
        package var page = false
        /// `limitBehavior: .never`: past a scroll's ends without snapping back to a step; `.always`: snapping there too.
        package var limit = "automatic"

        package init(step: Step, major: Step? = nil, page: Bool = false) {
            (self.step, self.major, self.page) = (step, major, page)
        }

    }
#endif
