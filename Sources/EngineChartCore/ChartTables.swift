#if canImport(SwiftUI)
    public import SwiftUI

    /// How a chart's writing is drawn, by name: the chart's modifiers (`chartXScale`, `chartXAxis`…) as what they do to
    /// the view holding the chart (`chartViewModifiers`), for the engine.
    public enum ChartTables {
        public typealias Modifier = @MainActor @Sendable (AnyView, ChartModifier) -> AnyView
    }
#endif
