#if canImport(Charts)
    import Charts
    public import SwiftUI

    /// How Swift Charts' writing is drawn, by name: the chart's modifiers (`chartXScale`, `chartXAxis`…) as what they
    /// do to the view holding the chart, and, where Swift Charts draws (`chartEngine` false), each mark as Swift
    /// Charts' mark and each of its modifiers as Swift Charts' modifier.
    public enum ChartTables {
        public typealias Modifier = @MainActor @Sendable (AnyView, ChartModifier) -> AnyView
        typealias Mark = @MainActor @Sendable (ChartNode) -> AnyChartContent?
        typealias MarkModifier = @MainActor @Sendable (AnyChartContent, ChartModifier) -> AnyChartContent

        static let marks: [String: Mark] = standardMarks
        static let markModifiers: [String: MarkModifier] = standardMarkModifiers
    }
#endif
