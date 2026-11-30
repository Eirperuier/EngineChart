import Foundation
import SwiftUI
import Testing

@testable import EngineChartCore

/// A pie's plot and legend where `chartLegend(position:alignment:spacing:)` puts them, as Swift Charts measured
/// (iOS 27, 390 by 200, four names, the legend 79.3 by 77.3 down the side, 284 by 14.1 under or over).
/// On the main actor: SwiftUI's alignments trap off it (Xcode 27.2).
@MainActor @Suite struct PieLayoutTests {
    func axes(_ position: String, _ alignment: Alignment? = nil, spacing: Double? = nil) -> ChartAxes {
        var axes = ChartAxes()
        axes.legendPosition = position
        axes.legendAlignment = alignment
        axes.legendSpacing = spacing
        return axes
    }

    let size = CGSize(width: 390, height: 200)
    let side = CGSize(width: 79.3, height: 77.3)

    /// Down the trailing side: the legend at the edge, the plot the rest less 8 (or the spacing written).
    @Test func besideTheTrailingSide() {
        let (plot, legend) = EnginePie.layout(size, legend: side, axes: axes("trailing", .center))
        #expect(abs(plot.width - 302.7) < 0.1 && plot.minX == 0 && plot.height == 200)
        #expect(abs(legend!.minX - 310.7) < 0.1 && abs(legend!.minY - 61.35) < 0.1)
        let spaced = EnginePie.layout(size, legend: side, axes: axes("trailing", .center, spacing: 16)).plot
        #expect(abs(spaced.width - 294.7) < 0.1)
        #expect(EnginePie.layout(size, legend: side, axes: axes("trailing", .top)).legend!.minY == 0)
    }

    /// Down the leading side: the plot after the legend and the room between.
    @Test func besideTheLeadingSide() {
        let (plot, legend) = EnginePie.layout(size, legend: side, axes: axes("leading", .center))
        #expect(abs(plot.minX - 87.3) < 0.1 && abs(plot.maxX - 390) < 0.01)
        #expect(legend!.minX == 0)
    }

    /// Over or under: the plot's height less the legend's and 3.2.
    @Test func overOrUnder() {
        let line = CGSize(width: 284, height: 14.1)
        let (top, over) = EnginePie.layout(size, legend: line, axes: axes("top", .center))
        #expect(abs(top.minY - 17.3) < 0.1 && over!.minY == 0 && abs(over!.minX - 53) < 0.1)
        let (bottom, under) = EnginePie.layout(size, legend: line, axes: axes("automatic"))
        #expect(abs(bottom.height - 182.7) < 0.1 && under!.minX == 0 && abs(under!.maxY - 200) < 0.01)
    }
}
