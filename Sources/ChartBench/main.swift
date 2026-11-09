import Charts
import ChartEngine
import CoreGraphics
import Foundation
import SwiftUI

// Swift Charts against the chart engine on the same data (docs/chart-engine.md §8): the time to
// draw a chart once, at 1k to 1M points, the whole series and a window a tenth of it (what a
// scrolling chart shows). Each case runs in rounds with the others between, its fastest run kept:
// the machine is never quiet. `swift run -c release ChartBench [rounds]`.

struct Point: Identifiable {
    let id: Int
    let date: Date
    let value: Double
}

/// A walk that stays positive, the same every run.
func walk(_ count: Int) -> [Point] {
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15
    var value = 100.0
    let start = Date(timeIntervalSince1970: 1_600_000_000)
    return (0..<count).map { index in
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        value = max(1, value + Double(Int64(bitPattern: state >> 1) % 2001 - 1000) / 400)
        return Point(id: index, date: start.addingTimeInterval(Double(index) * 3600), value: value)
    }
}

let size = CGSize(width: 361, height: 220)
let scale = 3.0
let rounds = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 5
let blue = CGColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)

@MainActor func render(_ view: some View) -> CGImage? {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = scale
    return pixels(renderer.cgImage)
}

/// The image with its pixels read, so one drawn lazily is drawn inside the timing.
@discardableResult func pixels(_ image: CGImage?) -> CGImage? {
    _ = image?.dataProvider?.data.map(CFDataGetLength)
    return image
}

func bitmap() -> CGContext {
    let context = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.scaleBy(x: scale, y: scale)
    return context
}

struct Case {
    let name: String
    let points: Int
    let run: @MainActor () -> Void
}

@MainActor func cases(points count: Int) -> [Case] {
    let data = walk(count)
    let window = Array(data.suffix(max(count / 10, 1)))
    let columns = SeriesColumns(x: data.map { $0.date.timeIntervalSince1970 }, y: data.map(\.value))
    let pyramid = MinMaxPyramid(columns)
    let low = 0.0
    let high = (data.map(\.value).max() ?? 1) * 1.05
    let all = TileFrame(start: columns.x.first!, end: columns.x.last! + 3600, low: low, high: high, size: size, scale: scale)
    var tenth = all
    tenth.start = window.first!.date.timeIntervalSince1970
    var result = [
        Case(name: "pyramid build", points: count) { _ = MinMaxPyramid(columns) },
        Case(name: "Charts LinePlot, all", points: count) {
            _ = render(Chart { LinePlot(data, x: .value("Time", \.date), y: .value("Value", \.value)) })
        },
        Case(name: "Charts LinePlot, tenth", points: count) {
            _ = render(Chart { LinePlot(window, x: .value("Time", \.date), y: .value("Value", \.value)) })
        },
        Case(name: "Charts LinePlot, all, no axes", points: count) {
            _ = render(
                Chart { LinePlot(data, x: .value("Time", \.date), y: .value("Value", \.value)) }
                    .chartXAxis(.hidden).chartYAxis(.hidden)
            )
        },
        Case(name: "Charts BarPlot, tenth", points: count) {
            _ = render(Chart { BarPlot(window, x: .value("Time", \.date), y: .value("Value", \.value)) })
        },
        Case(name: "engine line, all", points: count) {
            let context = bitmap()
            TileDrawing.line(pyramid, in: all, context: context, color: blue, width: 2)
            pixels(context.makeImage())
        },
        Case(name: "engine line, tenth", points: count) {
            let context = bitmap()
            TileDrawing.line(pyramid, in: tenth, context: context, color: blue, width: 2)
            pixels(context.makeImage())
        },
        Case(name: "engine line bevel, all", points: count) {
            let context = bitmap()
            context.setLineJoin(.bevel)
            TileDrawing.line(pyramid, in: all, context: context, color: blue, width: 2, join: .bevel)
            pixels(context.makeImage())
        },
        Case(name: "engine line path only, all", points: count) { _ = TileDrawing.linePath(pyramid, in: all) },
        Case(name: "Canvas stroke (SwiftUI Path), all", points: count) {
            let path = Path(TileDrawing.linePath(pyramid, in: all))
            _ = render(Canvas { context, _ in context.stroke(path, with: .color(.blue), style: StrokeStyle(lineWidth: 2, lineJoin: .round)) })
        },
        Case(name: "engine bars, tenth", points: count) {
            let context = bitmap()
            TileDrawing.bars(pyramid, slot: 3600, in: tenth, context: context, color: blue)
            pixels(context.makeImage())
        },
        Case(name: "Canvas line (engine columns), all", points: count) {
            _ = render(
                Canvas { context, _ in
                    context.withCGContext { cg in TileDrawing.line(pyramid, in: all, context: cg, color: blue, width: 2) }
                }
            )
        },
    ]
    // One mark a point, as the card renderer falls back to: only where it finishes.
    if count <= 10_000 {
        result.append(
            Case(name: "Charts ForEach LineMark, all", points: count) {
                _ = render(
                    Chart {
                        ForEach(data) { point in LineMark(x: .value("Time", point.date), y: .value("Value", point.value)) }
                    }
                )
            }
        )
    }
    return result
}

@MainActor func main() {
    var best: [String: Double] = [:]
    var order: [(String, Int)] = []
    for count in [1_000, 10_000, 100_000, 1_000_000] {
        let all = cases(points: count)
        for item in all { order.append((item.name, count)) }
        // A first run each, untimed: caches, fonts.
        for item in all { item.run() }
        for _ in 0..<rounds {
            for item in all {
                let start = DispatchTime.now().uptimeNanoseconds
                item.run()
                let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
                let key = "\(item.name)|\(count)"
                best[key] = min(best[key] ?? .infinity, ms)
            }
        }
        FileHandle.standardError.write("done \(count)\n".data(using: .utf8)!)
    }
    let names = order.map(\.0).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    print("case".padding(toLength: 38, withPad: " ", startingAt: 0), "1k", "10k", "100k", "1M", separator: "\t")
    for name in names {
        let cells = [1_000, 10_000, 100_000, 1_000_000].map { count in
            best["\(name)|\(count)"].map { String(format: "%.2f", $0) } ?? "—"
        }
        print(([name.padding(toLength: 38, withPad: " ", startingAt: 0)] + cells).joined(separator: "\t"))
    }
}

MainActor.assumeIsolated { main() }
