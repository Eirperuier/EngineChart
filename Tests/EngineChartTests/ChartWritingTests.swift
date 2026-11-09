import Foundation
import SwiftUI
import Testing

@testable import EngineChart

/// Charts written in Swift make the engine's writing as the card language makes it (CardUI's tests set the two side by
/// side as pictures).
@Suite struct ChartWritingTests {
    @Test func marksInALoopAreOneWrittenMarkEach() {
        let days = [3.0, 5, 2]
        let nodes = ChartLoopProbe.nodes {
            for (index, steps) in days.enumerated() {
                BarMark(x: .value("Day", index), y: .value("Steps", steps)).foregroundStyle(.orange)
            }
            RuleMark(y: .value("Average", 3.3)).blendMode(.plusDarker)
        }
        #expect(nodes.map(\.component) == ["BarMark", "BarMark", "BarMark", "RuleMark"])
        #expect(Set(nodes.prefix(3).map(\.id.written)).count == 1)
        #expect(nodes.prefix(3).map(\.id.elements) == [[.number(0)], [.number(1)], [.number(2)]])
        #expect(nodes[3].id.elements.isEmpty)
        #expect(nodes[0].modifiers.map(\.name) == ["foregroundStyle"])
        guard case .symbol(let x)? = nodes[1].arguments["x"] else {
            Issue.record("x isn't a plotted value")
            return
        }
        #expect(x.type == "PlottableValue" && x.name == "value")
        #expect(x.arguments["value"] == .number(1))
        guard case .symbol(let mode)? = nodes[3].modifiers.first?.arguments["mode"] else {
            Issue.record("no blend mode")
            return
        }
        #expect(mode.name == "plusDarker")
    }

    @Test func datesAtAUnitAndStylesAreWrittenAsTheEngineReadsThem() {
        let day = Date(timeIntervalSince1970: 1_791_097_200)
        let nodes = ChartLoopProbe.nodes {
            BarMark(x: .value("Day", day, unit: .day), y: .value("Steps", 4200), width: .ratio(0.6))
                .foregroundStyle(.linearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom))
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        guard case .symbol(let x)? = nodes.first?.arguments["x"], case .symbol(let unit)? = x.arguments["unit"] else {
            Issue.record("x has no unit")
            return
        }
        #expect(x.arguments["value"] == .date(day))
        #expect(unit.name == "day")
        guard case .symbol(let width)? = nodes.first?.arguments["width"] else { return }
        #expect(width.name == "ratio")
        let style = nodes.first?.modifiers.first { $0.name == "foregroundStyle" }?.arguments["style"]
        guard case .symbol(let gradient)? = style, case .symbol(let start)? = gradient.arguments["startPoint"] else {
            Issue.record("no gradient")
            return
        }
        #expect(gradient.name == "linearGradient" && start.name == "top")
        #expect(gradient.made?.style != nil)
        let clip = nodes.first?.modifiers.first { $0.name == "clipShape" }?.arguments["shape"]
        guard case .symbol(let shape)? = clip else { return }
        #expect(shape.name == "RoundedRectangle" && shape.arguments["cornerRadius"] == .number(5))
    }

    @Test func anAxisWritesItsMarksForEachValue() {
        let axis = AxisMarks(values: .stride(by: .day)) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
            AxisTick(length: 0, stroke: StrokeStyle(lineWidth: 2, lineCap: .round))
            AxisValueLabel(format: .dateTime.weekday(.narrow)).font(.caption)
        }
        let nodes = axis.axisNodes(in: ChartPlace())
        #expect(nodes.map(\.component) == ["AxisMarks"])
        let marks = nodes[0].layoutContent["content"]?.marks(ChartAxisValue(value: .date(.now), index: 0, count: 7)) ?? []
        #expect(marks.map(\.component) == ["AxisGridLine", "AxisTick", "AxisValueLabel"])
        #expect(marks[1].arguments["length"] == .number(0))
        #expect(marks[2].modifiers.map(\.name) == ["font"])
    }
}

/// Content's nodes, written where a chart's are.
enum ChartLoopProbe {
    static func nodes(@ChartContentBuilder _ content: () -> some ChartContent) -> [ChartNode] {
        content().chartNodes(in: ChartPlace())
    }
}

#if canImport(UIKit) && !os(watchOS)
    import UIKit

    /// A chart in UIKit (`ChartUIView`) draws in a window as the engine draws: its marks there.
    @MainActor @Suite struct ChartUIViewTests {
        @Test func aChartInUIKitDrawsItsMarks() async throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
            let chart = ChartUIView(
                Chart {
                    for (index, steps) in [3.0, 5, 2, 6].enumerated() {
                        BarMark(x: .value("Day", "\(index)"), y: .value("Steps", steps)).foregroundStyle(Color.orange)
                    }
                }
                .chartYScale(domain: 0...8)
            )
            chart.frame = window.bounds
            let controller = UIViewController()
            controller.view = chart
            window.rootViewController = controller
            window.makeKeyAndVisible()
            try await Task.sleep(for: .seconds(1))
            chart.layoutIfNeeded()
            // Its layers as they are: a test's window isn't put on a screen.
            let picture = UIGraphicsImageRenderer(bounds: chart.bounds).image { context in
                chart.layer.render(in: context.cgContext)
            }
            let pixels = try #require(picture.cgImage?.dataProvider?.data as Data?)
            // Orange where the bars are: one channel high, one low, whichever order the picture keeps them in.
            var orange = 0
            var drawn = 0
            stride(from: 0, to: pixels.count - 3, by: 4).forEach { index in
                let channels = [pixels[index], pixels[index + 1], pixels[index + 2]]
                if let high = channels.max(), let low = channels.min() {
                    if high > 200, low < 80 { orange += 1 }
                    if high < 250 { drawn += 1 }
                }
            }
            #expect(orange > 500, "no bars drawn: \(orange) colored, \(drawn) not white of \(pixels.count / 4)")
        }
    }
#endif
