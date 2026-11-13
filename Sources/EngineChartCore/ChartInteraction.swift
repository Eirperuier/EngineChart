#if canImport(SwiftUI)
    package import SwiftUI

    /// Interacting with a chart: `.chartGesture { proxy in … }` over the plot, `.chartPlotStyle { plot in … }`
    /// and `.chartXSelection(range:)` (StandardCatalog+ChartInteraction), as the engine takes them.
    extension ChartTables {
        static let chartInteractionFolds: [String: Fold] = [
            // A clear plot-sized view with the gesture (Lowering+ChartInteraction), over the plot: its
            // locations are the plot's, as `proxy.value(atX:)` reads them (EngineChartFrame).
            "chartGesture": { axes, modifier in axes.overlays.insert(ChartLayer(modifier, place: .plot), at: 0) },
            // The plot's modifiers, compiled onto an EmptyView, put on the plot: the engine styles its plot itself
            // (EngineChartFrame).
            "chartPlotStyle": { axes, modifier in
                guard let node = modifier.content["content"]?.first else { return }
                axes.plotStyle = node
            },
            // The axis's area, as large as the plot, given its modifiers: the engine draws its background behind
            // the plot (EngineAxisStyle).
            "chartXAxisStyle": { axes, modifier in
                guard let node = modifier.content["content"]?.first else { return }
                axes.axisStyles.append(node)
            },
            "chartYAxisStyle": { axes, modifier in
                guard let node = modifier.content["content"]?.first else { return }
                axes.axisStyles.append(node)
            },
        ]
    }

    /// The plot, with what `.chartPlotStyle { plot in plot.… }` gave it.
    package struct PlotStyled<Plot: View>: View {
        package var plot: Plot
        /// What the chart's modifier does to it, as written.
        package var restyle: ChartRestyle?

        package init(plot: Plot, restyle: ChartRestyle?) {
            (self.plot, self.restyle) = (plot, restyle)
        }

        package var body: some View {
            restyle?.apply(AnyView(plot)) ?? AnyView(plot)
        }
    }

    extension EnvironmentValues {
        /// `.chartXSelection(range: $span)`'s binding, for the chart under it, which knows whether its
        /// x axis holds dates or numbers.
        @Entry package var chartRangeSelection: ChartValue? = nil
        /// `.chartYSelection(range: $span)`'s, up y.
        @Entry package var chartYRangeSelection: ChartValue? = nil
    }
#endif
