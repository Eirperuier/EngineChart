#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI
    #if canImport(UIKit)
        import UIKit
    #else
        import AppKit
    #endif

    /// Swift Charts' scale for marks styled by a number (`foregroundStyle(by: .value("Level", 3.5))`), as it draws one
    /// (iOS 27, measured): each mark's color its value's place between the least and the most styled by, along a blue
    /// from the background's side to the system blue, blended perceptually (Oklab); `.tint` doesn't change it. The legend
    /// is that blue as a bar with its values as an axis rounds them. `chartForegroundStyleScale(range:)`'s colors split
    /// the values' range in as many equal parts instead, with no legend.
    struct EngineShades: Equatable {
        /// The least and most value styled by.
        var low: Double
        var high: Double
        /// `chartForegroundStyleScale(range:)`'s colors, a part of the range each; none for the blue.
        var steps: [Color] = []

        /// How many shades of the blue the marks are drawn in: 64 apart by about one level of each component, so
        /// a thousand points styled each their own still draw as a few layers.
        static let count = 64

        /// The scale where every mark styled by a value is styled by a number; nil where any by something else, or where
        /// the card maps values to colors itself. It stops at the first mark styled by anything else: most charts are
        /// styled by names, or not at all, and this is asked as often as the chart is drawn.
        @MainActor init?(_ marks: [ChartNode], axes: ChartAxes) {
            guard axes.styles.isEmpty, let (low, high) = Self.levels(marks) else { return nil }
            (self.low, self.high, self.steps) = (low, high, axes.styleRange)
        }

        /// The least and most number the marks are styled by, where all styled by a value are styled by a number.
        @MainActor private static func levels(_ marks: [ChartNode]) -> (Double, Double)? {
            ChartMarkFacts.survey(marks).levels
        }

        /// What a mark's first `foregroundStyle` is by, as written; nil where it isn't by a value.
        static func by(_ node: ChartNode) -> ChartValue? {
            guard let style = node.modifiers.first(where: { $0.name == "foregroundStyle" }),
                case .symbol(let by)? = style.arguments["by"]
            else { return nil }
            return by.arguments["value"] ?? .null
        }

        /// A style's number, where it's by one.
        static func level(_ style: ChartModifier?) -> Double? {
            guard case .symbol(let by)? = style?.arguments["by"], case .number(let number)? = by.arguments["value"]
            else { return nil }
            return number
        }

        /// Where a value falls between the least and the most, 0 to 1.
        func share(_ value: Double) -> Double {
            high > low ? min(max((value - low) / (high - low), 0), 1) : 1
        }

        /// Its shade: one of `count` along the blue, or its part's of the colors.
        func shade(_ value: Double) -> Int {
            if !steps.isEmpty { return min(Int(share(value) * Double(steps.count)), steps.count - 1) }
            return Int((share(value) * Double(Self.count - 1)).rounded())
        }

        func color(_ shade: Int) -> Color { steps.isEmpty ? Self.blues[shade] : steps[shade] }

        /// The legend's values, as an axis rounds the range (3 to 9 marks 2, 4, …, 10).
        var ticks: [Double] {
            let step = AxisTicks.automatic(low, high)
            let (bottom, top) = (
                (low / step).rounded(.down) * step,
                max((high / step).rounded(.up) * step, (low / step).rounded(.down) * step + step)
            )
            return stride(from: bottom, through: top + step / 1000, by: step).map { $0 }
        }

        // MARK: The blue

        static let blues: [Color] = (0..<count).map { share in
            #if canImport(UIKit)
                Color(uiColor: blue(Double(share) / Double(count - 1)))
            #else
                Color(nsColor: blue(Double(share) / Double(count - 1)))
            #endif
        }

        /// Its ends, as Swift Charts' are: (211, 231, 255) to the system blue (0, 136, 255) on light, (8, 14, 33) to
        /// (0, 145, 255) on dark.
        private typealias Components = (red: Double, green: Double, blue: Double)
        private static let ends: (light: (Components, Components), dark: (Components, Components)) = (
            ((211 / 255, 231 / 255, 1), (0, 136 / 255, 1)),
            ((8 / 255, 14 / 255, 33 / 255), (0, 145 / 255, 1))
        )

        /// The blue `share` of the way along, light or dark as where it's shown.
        static func blue(_ share: Double) -> ChartColor {
            #if canImport(UIKit) && !os(watchOS)
                UIColor { traits in mixed(share, dark: traits.userInterfaceStyle == .dark) }
            #elseif os(macOS)
                NSColor(name: nil) { appearance in
                    mixed(share, dark: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
                }
            #else
                mixed(share, dark: true)
            #endif
        }

        private static func mixed(_ share: Double, dark: Bool) -> ChartColor {
            let (from, to) = dark ? ends.dark : ends.light
            let (r, g, b) = oklab(from).mixed(with: oklab(to), share).linear
            #if canImport(UIKit)
                return UIColor(red: gamma(r), green: gamma(g), blue: gamma(b), alpha: 1)
            #else
                return NSColor(srgbRed: gamma(r), green: gamma(g), blue: gamma(b), alpha: 1)
            #endif
        }

        private static func oklab(_ color: Components) -> EngineChart.Oklab {
            let linear = { (c: Double) -> Double in c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return EngineChart.Oklab(linear: (linear(color.red), linear(color.green), linear(color.blue)))
        }

        private static func gamma(_ c: Double) -> CGFloat {
            let c = min(max(c, 0), 1)
            return CGFloat(c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055)
        }
    }

    /// The legend of a scale by number, as Swift Charts draws it under the chart (iOS 27, measured): a bar 120 by 12
    /// points in the blue, 4 points in from the chart's edge (more where its first value's label is wider than 8), the
    /// values under it each on a tick 1 point wide and 4 long in tertiary label, caption 2 in secondary label 2 points
    /// below. The blue runs from where the least value is to where the most is, its ends' colors past them.
    struct EngineShadeLegend: View {
        var shades: EngineShades

        static let width = 120.0
        static let height = 12.0
        static let tick = 4.0
        static let labelGap = 2.0

        /// Drawn as a figure (EngineShadeLegendFigure).
        var body: some View { EngineFigureShown(host: EngineShadeLegendFigure(shades: shades)) }

        /// Its labels, written to the ticks' step.
        static func labels(_ ticks: [Double]) -> [String] {
            let step = ticks.count > 1 ? ticks[1] - ticks[0] : 1
            let decimals = step >= 1 ? 0 : Int(-log10(step).rounded(.down))
            return ticks.map {
                $0.formatted(.number.precision(.fractionLength($0 == 0 ? 0 : decimals)).rounded(rule: .toNearestOrEven))
            }
        }
    }

    /// The scale's legend as a figure: the blue a gradient, its ticks and values under it, set as EngineShadeLegend says.
    struct EngineShadeLegendFigure: EngineFigureHost {
        var shades: EngineShades

        /// A line of caption 2 as SwiftUI sets it: up to the next pixel.
        private static func line(_ traits: ChartTraits) -> CGFloat {
            let scale = max(traits.scale, 1)
            return ceil(traits.font(.caption2).lineHeight * scale) / scale
        }

        /// How far in it starts: 4 points, more where its first value's label is wider than 8.
        private func leading(_ labels: [String], _ traits: ChartTraits) -> CGFloat {
            let first =
                labels.first.map { ($0 as NSString).size(withAttributes: [.font: traits.font(.caption2)]).width } ?? 0
            return max(4, first / 2)
        }

        /// At its own size.
        func size(_ proposal: ProposedViewSize, traits: ChartTraits) -> CGSize? {
            let labels = EngineShadeLegend.labels(shades.ticks)
            let height =
                4 + EngineShadeLegend.height + EngineShadeLegend.tick + EngineShadeLegend.labelGap + Self.line(traits)
                + 2.0 / 3
            return CGSize(width: leading(labels, traits) + EngineShadeLegend.width, height: height)
        }

        func figure(in size: CGSize, traits: ChartTraits) -> EngineFigure {
            var figure = EngineFigure()
            let ticks = shades.ticks
            let labels = EngineShadeLegend.labels(ticks)
            let (bottom, top) = (ticks.first ?? shades.low, ticks.last ?? shades.high)
            let place = { (value: Double) in top > bottom ? (value - bottom) / (top - bottom) : 0 }
            let left = leading(labels, traits)
            let (width, height) = (EngineShadeLegend.width, EngineShadeLegend.height)
            // The blue in steps, perceptually, its ends' colors past the least and the most.
            let (from, to) = (place(shades.low), place(shades.high))
            figure.elements.append(
                .gradient(
                    colors: (0...16).map { traits.resolve(EngineShades.blue(Double($0) / 16)) },
                    locations: (0...16).map { from + (to - from) * Double($0) / 16 },
                    start: CGPoint(x: 0, y: 0.5),
                    end: CGPoint(x: 1, y: 0.5),
                    frame: CGRect(x: left, y: 4, width: width, height: height)
                )
            )
            let tick = traits.resolve(.chartLine)
            let font = traits.font(.caption2)
            let secondary = traits.resolve(.chartLabel)
            let line = Self.line(traits)
            for (value, label) in zip(ticks, labels) {
                let x = left + place(value) * width
                figure.elements.append(
                    .rect(CGRect(x: x - 0.5, y: 4 + height, width: 1, height: EngineShadeLegend.tick), color: tick)
                )
                let size = (label as NSString).size(withAttributes: [.font: font])
                let frame = CGRect(
                    x: x - size.width / 2,
                    y: 4 + height + EngineShadeLegend.tick + EngineShadeLegend.labelGap,
                    width: ceil(size.width) + 1,
                    height: line
                )
                figure.elements.append(.words(label, font: font, color: secondary, frame: frame, truncates: false))
            }
            return figure
        }
    }
#endif
