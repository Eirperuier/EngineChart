#if canImport(SwiftUI)
    public import SwiftUI

    /// How a chart's writing is drawn, by name: the chart's modifiers (`chartXScale`, `chartXAxis`…) as what they do to
    /// the view holding the chart (`chartViewModifiers`), for the engine, and Swift Charts' drawing beside it where a
    /// lab installs it (`swiftCharts`).
    public enum ChartTables {
        public typealias Modifier = @MainActor @Sendable (AnyView, ChartModifier) -> AnyView

        /// Swift Charts' drawing of the same writing, where a lab installs it (EngineChartSwiftCharts,
        /// `SwiftChartsLab.install()`) to set the two side by side: charts under `chartEngine` false are drawn by it.
        /// Nil in an app, where the engine draws every chart and Swift Charts isn't loaded.
        @MainActor public static var swiftCharts: SwiftChartsPath?
    }

    /// Swift Charts' drawing of a chart's writing (EngineChartSwiftCharts): the chart, where `chartEngine` is false, and
    /// what each of the chart's modifiers does to the view holding it in Swift Charts, after what it does for the
    /// engine.
    public struct SwiftChartsPath: Sendable {
        public var chart: @MainActor @Sendable ([ChartNode]) -> AnyView
        public var viewModifiers: [String: ChartTables.Modifier]

        public init(chart: @escaping @MainActor @Sendable ([ChartNode]) -> AnyView, viewModifiers: [String: ChartTables.Modifier]) {
            (self.chart, self.viewModifiers) = (chart, viewModifiers)
        }
    }
#endif
