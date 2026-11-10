#if canImport(Charts) && !NO_SWIFT_CHARTS
    import Charts
    import EngineChartCore
    import SwiftUI

    /// Points' annotations, placed by the chart rather than each by its own
    /// point: Swift Charts puts every one where its mark says, so labels of
    /// points close together land on each other. Here each takes the first
    /// side of its point, the one written first, where it overlaps no label
    /// placed before it and no other point and stays inside the plot; one
    /// with no such side isn't shown, unless it's bigger than the least:
    /// then any side free of labels and inside the plot will do. Bigger
    /// points place first, then in the order written.
    struct PointLabels: View {
        struct Point {
            var id: ChartNodeID
            var x: Plots.Datum
            var y: Plots.Datum
            /// The point's width.
            var size: CGFloat
            var side: Side?
            var content: ChartViews?
        }

        /// Where a label sits by its point.
        enum Side: String, CaseIterable {
            case trailing, leading, top, bottom, topTrailing, bottomTrailing, topLeading, bottomLeading
        }

        var points: [Point]
        var lines: [[(x: Plots.Datum, y: Plots.Datum)]] = []
        var proxy: ChartProxy

        /// The annotated points among a chart's marks.
        static func points(_ marks: [ChartNode]) -> [Point] {
            marks.compactMap { node in
                guard node.component == "PointMark",
                    let annotation = node.modifiers.last(where: { $0.name == "annotation" }),
                    let x = datum(node.arguments["x"]), let y = datum(node.arguments["y"])
                else { return nil }
                // A symbol's size is its area.
                let area = node.modifiers.last { $0.name == "symbolSize" }.flatMap {
                    ChartValues.number($0.arguments["size"])
                }
                return Point(
                    id: node.id,
                    x: x,
                    y: y,
                    size: (area ?? 30).squareRoot(),
                    side: side(annotation.arguments["position"]),
                    content: annotation.views["content"]
                )
            }
        }

        /// The lines among a chart's marks, each as its points in order: a
        /// label over a line hides it.
        static func lines(_ marks: [ChartNode]) -> [[(x: Plots.Datum, y: Plots.Datum)]] {
            var series: [String: [(x: Plots.Datum, y: Plots.Datum)]] = [:]
            var order: [String] = []
            for node in marks where node.component == "LineMark" {
                guard let x = datum(node.arguments["x"]), let y = datum(node.arguments["y"]) else { continue }
                let name: String =
                    switch datum(node.arguments["series"]) {
                    case .text(let text)?: text
                    case .number(let number)?: "\(number)"
                    default: ""
                    }
                if series[name] == nil { order.append(name) }
                series[name, default: []].append((x, y))
            }
            return order.compactMap { series[$0] }
        }

        /// Whether a mark's annotation is placed here, not by Swift Charts.
        nonisolated static func places(_ node: ChartNode, _ modifier: ChartModifier) -> Bool {
            node.component == "PointMark" && modifier.name == "annotation"
        }

        private static func side(_ value: ChartValue?) -> Side? {
            guard case .symbol(let symbol)? = value else { return nil }
            return Side(rawValue: symbol.name)
        }

        private static func datum(_ value: ChartValue?) -> Plots.Datum? {
            guard case .symbol(let symbol)? = value, symbol.name == "value" else { return nil }
            return Plots.datum(symbol.arguments["value"])
        }

        var body: some View {
            GeometryReader { geometry in
                let plot = proxy.plotFrame.map { geometry[$0] } ?? CGRect(origin: .zero, size: geometry.size)
                let placed = points.compactMap { point -> (Point, CGPoint)? in
                    guard let x = position(x: point.x), let y = position(y: point.y) else { return nil }
                    return (point, CGPoint(x: plot.minX + x, y: plot.minY + y))
                }
                let segments = lines.flatMap { line in
                    let at = line.compactMap { point -> CGPoint? in
                        guard let x = position(x: point.x), let y = position(y: point.y) else { return nil }
                        return CGPoint(x: plot.minX + x, y: plot.minY + y)
                    }
                    return zip(at, at.dropFirst()).map { [$0, $1] }
                }
                PlacedLabels(
                    centers: placed.map(\.1),
                    sizes: placed.map(\.0.size),
                    sides: placed.map(\.0.side),
                    segments: segments,
                    bounds: plot
                ) {
                    ForEach(placed, id: \.0.id) { point, _ in
                        HeldViews(views: point.content).fixedSize()
                    }
                }
            }
            .allowsHitTesting(false)
        }

        private func position(x datum: Plots.Datum) -> CGFloat? {
            switch datum {
            case .number(let number): proxy.position(forX: number)
            case .date(let date): proxy.position(forX: date)
            case .text(let text): proxy.position(forX: text)
            }
        }

        private func position(y datum: Plots.Datum) -> CGFloat? {
            switch datum {
            case .number(let number): proxy.position(forY: number)
            case .date(let date): proxy.position(forY: date)
            case .text(let text): proxy.position(forY: text)
            }
        }
    }

    /// Labels by their points, each on the first free side.
    struct PlacedLabels: Layout {
        var centers: [CGPoint]
        var sizes: [CGFloat]
        var sides: [PointLabels.Side?]
        /// Lines' segments, which labels keep off while they can.
        var segments: [[CGPoint]]
        var bounds: CGRect
        /// Between a point's edge and its label.
        let gap = 3.0

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            proposal.replacingUnspecifiedDimensions()
        }

        func placeSubviews(in rect: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
            for (index, frame) in frames(of: sizes).enumerated() {
                guard let frame else {
                    subviews[index].place(at: CGPoint(x: -100_000, y: 0), proposal: .zero)
                    continue
                }
                subviews[index].place(
                    at: CGPoint(x: rect.minX + frame.minX, y: rect.minY + frame.minY),
                    proposal: ProposedViewSize(frame.size)
                )
            }
        }

        /// Where labels of these sizes go, one for each point in order; nil
        /// for one with no room.
        func frames(of labels: [CGSize]) -> [CGRect?] {
            let count = min(labels.count, centers.count)
            let dots = (0..<count).map { index in
                let radius = sizes[index] / 2
                return CGRect(
                    x: centers[index].x - radius,
                    y: centers[index].y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
            }
            let order = (0..<count).sorted { sizes[$0] > sizes[$1] || (sizes[$0] == sizes[$1] && $0 < $1) }
            let least = sizes.prefix(count).min() ?? 0
            var taken: [CGRect] = []
            var placed = [CGRect?](repeating: nil, count: count)
            for index in order {
                let preferred = sides[index].map { [$0] } ?? []
                let free = (preferred + PointLabels.Side.allCases).compactMap {
                    inside(frame(of: labels[index], by: dots[index], on: $0), $0)
                }
                .filter { frame in !taken.contains { $0.intersects(frame) } }
                var frames = free.filter { frame in
                    let own = distance(frame, centers[index])
                    return !dots.indices.contains { other in
                        // Nearer another point, it reads as that one's.
                        other != index && (dots[other].intersects(frame) || distance(frame, centers[other]) < own)
                    }
                }
                // A point drawn larger than the least is one the chart is
                // about: named even among others, on the side that covers
                // the fewest of them.
                if frames.isEmpty, sizes[index] > least {
                    let covered = free.map { frame in
                        dots.indices.filter { $0 != index && dots[$0].intersects(frame) }.count
                    }
                    frames = free.indices.sorted { covered[$0] < covered[$1] }.map { free[$0] }
                }
                // Off the lines if it can be; over one rather than not at all.
                guard
                    let frame = frames.first(where: { frame in !segments.contains { crosses(frame, $0[0], $0[1]) } })
                        ?? frames.first
                else { continue }
                taken.append(frame.insetBy(dx: -2, dy: -1))
                placed[index] = frame
            }
            return placed
        }

        /// A frame moved inside the plot, along its side by up to half its
        /// length: a label by a point at the edge leans in rather than
        /// going. Nil when that isn't enough.
        private func inside(_ frame: CGRect, _ side: PointLabels.Side) -> CGRect? {
            var frame = frame
            let along: (x: CGFloat, y: CGFloat) =
                switch side {
                case .trailing, .leading: (0, frame.height / 2)
                case .top, .bottom: (frame.width / 2, 0)
                default: (0, 0)
                }
            let dx = max(bounds.minX - frame.minX, 0) + min(bounds.maxX - frame.maxX, 0)
            let dy = max(bounds.minY - frame.minY, 0) + min(bounds.maxY - frame.maxY, 0)
            guard abs(dx) <= along.x + 1, abs(dy) <= along.y + 1 else { return nil }
            frame = frame.offsetBy(dx: dx, dy: dy)
            return frame
        }

        /// Whether a segment passes through a frame.
        private func crosses(_ frame: CGRect, _ a: CGPoint, _ b: CGPoint) -> Bool {
            if frame.contains(a) || frame.contains(b) { return true }
            let corners = [
                CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.minY),
                CGPoint(x: frame.maxX, y: frame.maxY), CGPoint(x: frame.minX, y: frame.maxY),
            ]
            return corners.indices.contains { index in
                intersect(a, b, corners[index], corners[(index + 1) % 4])
            }
        }

        private func intersect(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> Bool {
            func turn(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> CGFloat {
                (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x)
            }
            return turn(a, b, c) * turn(a, b, d) < 0 && turn(c, d, a) * turn(c, d, b) < 0
        }

        /// From a frame's nearest edge to a point; zero inside.
        private func distance(_ frame: CGRect, _ point: CGPoint) -> CGFloat {
            let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
            let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
            return (dx * dx + dy * dy).squareRoot()
        }

        private func frame(of size: CGSize, by dot: CGRect, on side: PointLabels.Side) -> CGRect {
            let x: CGFloat =
                switch side {
                case .trailing, .topTrailing, .bottomTrailing: dot.maxX + gap
                case .leading, .topLeading, .bottomLeading: dot.minX - gap - size.width
                case .top, .bottom: dot.midX - size.width / 2
                }
            let y: CGFloat =
                switch side {
                case .trailing, .leading: dot.midY - size.height / 2
                case .top: dot.minY - gap - size.height
                case .bottom: dot.maxY + gap
                // Diagonal: the label's near corner by the dot, a little in.
                case .topTrailing, .topLeading: dot.minY - size.height + 2
                case .bottomTrailing, .bottomLeading: dot.maxY - 2
                }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
#endif
