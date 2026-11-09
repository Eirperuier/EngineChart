#if canImport(SwiftUI)
    public import SwiftUI

    extension EnvironmentValues {
        /// Charts drawn as paths and words, not views of their own: where what's drawn becomes a picture
        /// (ImageRenderer), where the views can't be.
        @Entry public var chartDrawsIntoImage = false
        /// Whether UIKit views can stand among the views (not where WidgetKit draws them): where they can't, charts
        /// are drawn as for `chartDrawsIntoImage`.
        @Entry public var chartHostsUIKitViews = true
        /// Whether the engine draws the charts; Swift Charts where it's false and a lab installed it
        /// (`ChartTables.swiftCharts`), to set the two side by side.
        @Entry public var chartEngine = true
        /// The colors of the text where a chart reads on a background or a field, by level (primary, secondary,
        /// tertiary): its marks' and its axes' where they say none, as Swift Charts colors them there; nil on the
        /// plain panel, the accent.
        @Entry public var chartInk: [Color]? = nil
    }
#endif
