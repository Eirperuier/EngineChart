#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI


    /// Under a chart the engine draws, its series as Swift Charts' legend shows them: a dot in each
    /// one's color and its name.
    struct EngineLegend: View {
        var entries: [(name: String, color: Color)]
        /// Each series' shape, where its marks have one; else a dot.
        var symbols: [String: PointSymbol] = [:]
        /// Entries shown as a line in their style (`lineStyle(by:)`), nil dashes a solid one; entries shown
        /// as a disc as wide as their size (`symbolSize(by:)`).
        var dashes: [String: StrokeStyle] = [:]
        var discs: [String: Double] = [:]
        /// An entry a line, as beside a chart.
        var down = false

        init(entries: [(name: String, color: Color)], symbols: [String: PointSymbol] = [:], down: Bool = false) {
            (self.entries, self.symbols, self.down) = (entries, symbols, down)
        }

        /// Drawn as a figure (EngineLegendFigure), laid out as Swift Charts lays its legend.
        var body: some View { EngineFigureShown(host: EngineLegendFigure(legend: self)) }
    }

    /// A chart's legend (`EngineLegend`'s entries) as a figure, laid out as Swift Charts lays its own (iOS 27,
    /// measured): each entry its mark (a shape 8 points across, a line 16 long, a disc as wide as its size) and
    /// 5 points on its name, in caption2, secondary; in as many columns as fit, each as wide as its widest entry,
    /// 8 points apart and 8.2 between lines; one line where they all fit; down the side an entry a line.
    struct EngineLegendFigure: EngineFigureHost {
        var legend: EngineLegend

        static let spacing: CGFloat = 8
        static let lineSpacing: CGFloat = 8.2
        static let markGap: CGFloat = 5

        /// An entry's mark's size: a disc as wide as its size, a line 16 by 8, a shape 8 across.
        private func markSize(_ name: String) -> CGSize {
            if let disc = legend.discs[name] { return CGSize(width: disc, height: disc) }
            if legend.dashes[name] != nil { return CGSize(width: 16, height: 8) }
            return CGSize(width: 8, height: 8)
        }

        /// A name's size on one line, as SwiftUI sizes text: up to the next pixel.
        private static func textSize(_ name: String, font: ChartFont, scale: CGFloat) -> CGSize {
            let scale = max(scale, 1)
            let size = (name as NSString).size(withAttributes: [.font: font])
            return CGSize(width: ceil(size.width * scale) / scale, height: ceil(font.lineHeight * scale) / scale)
        }

        /// Each entry's size: its mark, the gap, its name on one line.
        private func sizes(_ traits: ChartTraits) -> [CGSize] {
            let font = traits.font(.caption2)
            return legend.entries.map { entry in
                let mark = markSize(entry.name)
                let text = Self.textSize(entry.name, font: font, scale: traits.scale)
                return CGSize(width: mark.width + Self.markGap + text.width, height: max(mark.height, text.height))
            }
        }

        /// How many columns fit in `width`, and their widths: all on one line where they fit (a little to spare,
        /// iOS 27, measured: four names 179 wide wrap in 179.2, not in 179.6); one column down the side.
        private func columns(_ sizes: [CGSize], width: CGFloat?) -> [CGFloat] {
            guard !sizes.isEmpty else { return [] }
            if legend.down { return [sizes.map(\.width).max() ?? 0] }
            for count in stride(from: sizes.count, through: 1, by: -1) {
                var widths = [CGFloat](repeating: 0, count: count)
                for (index, size) in sizes.enumerated() {
                    widths[index % count] = max(widths[index % count], size.width)
                }
                let total = widths.reduce(0, +) + Self.spacing * CGFloat(count - 1)
                guard count > 1, let width, total + 0.25 > width else { return widths }
            }
            return [sizes.map(\.width).max() ?? 0]
        }

        private func lines(_ sizes: [CGSize], count: Int) -> [CGFloat] {
            stride(from: 0, to: sizes.count, by: max(count, 1)).map { start in
                sizes[start..<min(start + count, sizes.count)].map(\.height).max() ?? 0
            }
        }

        /// Its size laid out in `width` (any where nil).
        func size(fitting width: CGFloat?, traits: ChartTraits) -> CGSize {
            let sizes = sizes(traits)
            let widths = columns(sizes, width: width)
            let heights = lines(sizes, count: widths.count)
            let spacing = legend.down ? 0 : Self.spacing
            return CGSize(
                width: widths.reduce(0, +) + spacing * CGFloat(max(widths.count - 1, 0)),
                height: heights.reduce(0, +) + Self.lineSpacing * CGFloat(max(heights.count - 1, 0))
            )
        }

        /// As wide as its columns where it's offered, as high as its lines.
        func size(_ proposal: ProposedViewSize, traits: ChartTraits) -> CGSize? {
            size(fitting: proposal.width.flatMap { $0.isFinite ? $0 : nil }, traits: traits)
        }

        func figure(in size: CGSize, traits: ChartTraits) -> EngineFigure {
            var figure = EngineFigure()
            let font = traits.font(.caption2)
            let secondary = traits.resolve(.chartLabel)
            let sizes = sizes(traits)
            // In the width it was given, which is what it said it takes where its columns fit (they want a little
            // to spare when they're offered room).
            let widths = columns(sizes, width: size.width + 1)
            let heights = lines(sizes, count: widths.count)
            var y: CGFloat = 0
            for (line, height) in heights.enumerated() {
                var x: CGFloat = 0
                for column in widths.indices {
                    let index = line * widths.count + column
                    guard index < legend.entries.count else { break }
                    let entry = legend.entries[index]
                    let middle = y + height / 2
                    let color = traits.resolve(ChartColor(entry.color))
                    let mark = markSize(entry.name)
                    let markFrame = CGRect(x: x, y: middle - mark.height / 2, width: mark.width, height: mark.height)
                    if legend.discs[entry.name] != nil {
                        let path = CGPath(ellipseIn: markFrame, transform: nil)
                        figure.elements.append(
                            .shape(path: path, fill: color, evenOdd: false, stroke: nil, style: StrokeStyle())
                        )
                    } else if let dash = legend.dashes[entry.name] {
                        // A line across its middle in its style, as Swift Charts draws one (iOS 27, measured).
                        let path = CGMutablePath()
                        path.move(to: CGPoint(x: markFrame.minX, y: middle))
                        path.addLine(to: CGPoint(x: markFrame.maxX, y: middle))
                        let style = StrokeStyle(
                            lineWidth: dash.lineWidth,
                            lineCap: dash.lineCap,
                            lineJoin: dash.lineJoin,
                            miterLimit: 10,
                            dash: dash.dash,
                            dashPhase: dash.dashPhase
                        )
                        figure.elements.append(
                            .shape(path: path, fill: nil, evenOdd: false, stroke: color, style: style)
                        )
                    } else {
                        let path = CGMutablePath()
                        (legend.symbols[entry.name] ?? .circle).add(
                            to: path,
                            at: CGPoint(x: markFrame.midX, y: markFrame.midY),
                            radius: min(mark.width, mark.height) / 2
                        )
                        figure.elements.append(
                            .shape(path: path, fill: color, evenOdd: false, stroke: nil, style: StrokeStyle())
                        )
                    }
                    let textSize = Self.textSize(entry.name, font: font, scale: traits.scale)
                    let frame = CGRect(
                        x: x + mark.width + Self.markGap,
                        y: middle - textSize.height / 2,
                        width: textSize.width + 1,
                        height: textSize.height
                    )
                    figure.elements.append(
                        .words(entry.name, font: font, color: secondary, frame: frame, truncates: true)
                    )
                    x += widths[column] + (legend.down ? 0 : Self.spacing)
                }
                y += height + Self.lineSpacing
            }
            return figure
        }
    }
#endif
