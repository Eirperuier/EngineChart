#if canImport(SwiftUI)
    public import SwiftUI

    extension EnvironmentValues {
        /// Whether UIKit views can stand among the views (not where WidgetKit draws them): where they can't, charts
        /// are drawn as SwiftUI's paths and words, not views of their own (EngineStill).
        @Entry public var chartHostsUIKitViews = true
        /// The colors of the text where a chart reads on a background or a field, by level (primary, secondary,
        /// tertiary): its marks' and its axes' where they say none, as Swift Charts colors them there; nil on the
        /// plain panel, the accent.
        @Entry public var chartInk: [Color]? = nil
    }
#endif
