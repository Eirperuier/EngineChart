#if canImport(Charts) && !NO_SWIFT_CHARTS
    import Charts
    import EngineChartCore
    import SwiftUI

    /// How a chart's writing is drawn by Swift Charts, by name: each mark as Swift Charts' mark and each of its
    /// modifiers as Swift Charts' modifier, and the chart's modifiers as Swift Charts' own on the view holding it.
    enum SwiftChartsTables {
        typealias Mark = @MainActor @Sendable (ChartNode) -> AnyChartContent?
        typealias MarkModifier = @MainActor @Sendable (AnyChartContent, ChartModifier) -> AnyChartContent

        static let marks: [String: Mark] = standardMarks
        static let markModifiers: [String: MarkModifier] = standardMarkModifiers
        static let viewModifiers: [String: ChartTables.Modifier] = chartInteractionModifiers.merging(chartAxisModifiers) {
            first, _ in first
        }
    }

    /// Swift Charts beside the engine, for a lab (PageLab, CardLab).
    public enum SwiftChartsLab {
        /// Charts under `chartEngine` false drawn by Swift Charts from now on, to set beside the engine's: at launch.
        @MainActor public static func install() {
            ChartTables.swiftCharts = SwiftChartsPath(
                chart: { marks in AnyView(SwiftChartsChart(marks: marks)) },
                viewModifiers: SwiftChartsTables.viewModifiers
            )
        }
    }
#endif
