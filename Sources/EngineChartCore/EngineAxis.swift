#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI

    /// An axis's marks for the engine, as the card wrote them in `chartXAxis`/`chartYAxis`
    /// (`AxisMarks(values:) { value in AxisGridLine(…); AxisValueLabel(format:) }`), else Swift Charts'
    /// own (docs/chart-engine.md §9.3). Each value's marks are worked out once and kept: a card's
    /// closure is evaluated once per value, not per frame.
    @MainActor final class EngineAxis {
        /// Where its marks go.
        let values: AxisValues
        /// Whether it reads dates (seconds since 1970) rather than numbers.
        let dates: Bool
        /// Whether it runs along x, its lines up the plot.
        let x: Bool
        /// Whether its values stand on the plot's leading side (`position: .leading`), not trailing.
        var leading = false
        /// Whether x's marks stand over the plot (`position: .top`), not under it.
        var top = false
        /// The names it reads, a band each from its number to the next, where it reads names.
        var names: [String] = []
        /// The card's text's colors where it reads on a background or a field (`ChartAxes.ink`), for its marks' styles.
        var ink: [Color]?
        /// Names down y, each inside its row at the top, the plot the chart's whole width.
        var inside = false
        /// How its labels stand to the plot (`AxisMarks(preset:)`), as Swift Charts' (iOS 27, measured): `.inset`
        /// inside it, which takes the whole chart, each over its line on y, by its value's side on x, 4
        /// points in; `.extended` on y over its line beside the plot; `.aligned` on x centered on its value,
        /// the ends' too.
        var preset = Preset.automatic
        /// The format its own labels' dates are written in (`AxisMarks(format:)`), else by the unit they step by.
        var format: Date.FormatStyle?
        enum Preset: String { case automatic, aligned, inset, extended }
        /// Whether its values stand inside the plot, which has the chart's whole width or height.
        var inPlot: Bool { inside || preset == .inset }
        /// The marks at a value, as written (`AxisMarks { value in … }`), given its index among the values and their
        /// count; nil draws Swift Charts' own.
        var written: ((Double, Int, Int) -> [Part])?
        /// How much of x shows at once, which picks Swift Charts' automatic dates and their labels.
        private let visible: Double
        private var made: [Mark: [Part]] = [:]
        private struct Mark: Hashable {
            var value: Double
            var index: Int
            var count: Int
        }

        enum Part {
            case grid(Line)
            /// `length` in points; written nil, as long as Swift Charts' own (17 on x, down past the label; 4 on y), as
            /// `parts(at:index:count:)` gives it.
            case tick(Line, length: Double?)
            case label(Label)
        }

        struct Line: Equatable {
            var width: Double
            var dash: [Double]
            var color: ChartColor
            /// Its ends as its stroke says: round, a tick 0 long is a dot, as Swift Charts draws it (iOS 27, measured:
            /// `AxisTick(length: 0, stroke: StrokeStyle(lineWidth: 3, lineCap: .round))` a dot 3 wide on the plot's edge),
            /// as Health draws the hours between its labels (HealthVisualization's diagrams).
            var cap = CGLineCap.butt
        }

        struct Label {
            var text: String
            var font: ChartFont
            var color: ChartColor
            /// The label's point that stands at the value (`anchor:`); nil as Swift Charts puts it.
            var anchor: UnitPoint?
            /// In the middle of the step after the value (`centered: true`).
            var centered: Bool
            /// `horizontalSpacing`, `verticalSpacing`: how far it stands off its value, nil as Swift Charts.
            var spacing: (x: Double?, y: Double?) = (nil, nil)
            /// Turned to read down (`orientation: .vertical`, 1) or up (`.verticalReversed`, -1); 0 across.
            var turned = 0
            /// How far from the label before it one must stand to be shown (`collisionResolution: .greedy`), nil
            /// shown however close (`.automatic`, `.disabled`, `.truncate`, iOS 27, measured: overlapping).
            var apart: Double? = 4
            /// `.greedy(priority:)`: kept before those of lower priority it runs into, whatever their order.
            var priority = 0.0
            /// Cut short with an ellipsis to the step to the next value, as Swift Charts' own labels on x are
            /// (no `AxisValueLabel` written, iOS 27, measured: "25,…" "Oct 20…", never left out).
            var fits = false
            /// Where its own `AxisMarks` stands its labels: a chart's axes each place theirs.
            var placement = Placement()

            /// How far it reaches down from its value, across or turned.
            var extent: Double {
                turned == 0 ? font.lineHeight : (text as NSString).size(withAttributes: [.font: font]).width
            }
        }

        /// Where an axis stands its labels (`AxisMarks(preset:position:)`).
        struct Placement {
            var leading = false
            var preset = Preset.automatic
            var inside = false
            var inPlot: Bool { inside || preset == .inset }
        }

        init(values: AxisValues, dates: Bool, x: Bool, visible: Double, written: ((Double, Int, Int) -> [Part])? = nil) {
            self.values = values
            self.dates = dates
            self.x = x
            self.visible = visible
            self.written = written
        }

        /// The values from `low` to `high`: on a time axis, those starting from `low` up to `high`, a
        /// stride of days counted from `anchor` (where x starts).
        /// Scrolling along it, `window` of it showing at once: its automatic values a step apart for the window, not
        /// for what shows now, so they move with what scrolls, as Swift Charts' do.
        /// `rounded`: a scale rounded out from what's plotted, not written (`AxisValues.numbers`).
        func values(
            _ low: Double,
            _ high: Double,
            anchor: Double? = nil,
            window: Double? = nil,
            rounded: Bool = false
        ) -> [Double] {
            if dates {
                if let anchor { counted = anchor }
                return values.dates(from: low, to: high, visible: visible, anchor: anchor)
            }
            let found =
                if case .automatic(let count) = values, let window {
                    AxisValues.step(AxisTicks.step(0, window, count: count)).numbers(low, high)
                } else {
                    values.numbers(low, high, rounded: rounded)
                }
            // Every number written to the step's decimals, as Swift Charts writes them: 0.5, 1.0, 1.5; none
            // from a step of 1 on, a half to the even one (iOS 27, measured: [0, 2.5, 5] reads 0, 2, 5,
            // [0, 0.25, 0.75] 0.25 and 0.75).
            if found.count > 1 {
                let step = found[1] - found[0]
                let digits = step >= 1 ? 0 : (0...6).first { digits in
                    let shifted = step * pow(10, Double(digits))
                    return abs(shifted - shifted.rounded()) < 1e-6
                } ?? 6
                if digits != decimals { (decimals, made) = (digits, [:]) }
            }
            return found
        }

        /// How much more room under the plot than Swift Charts' own its marks take, which x's height grows by
        /// (iOS 27, measured): its labels' `verticalSpacing` past 4 (10 takes 6 points from the plot), their lines'
        /// height past caption 2's, and a tick given a length in points, all of it (10 takes 10, 20 takes 20).
        /// Turned labels reach down as long as the longest of `values`' (iOS 27, measured: "Sep 30" turned takes 42
        /// points, not 18).
        func drop(over values: [Double]) -> Double {
            let labels = (values.isEmpty ? [0] : values).enumerated().compactMap { index, value in
                parts(at: value, index: index, count: max(values.count, 1)).lazy
                    .compactMap { if case .label(let label) = $0 { label } else { nil } }.first
            }
            guard let label = labels.first else { return givenTick }
            let extent = labels.map(\.extent).max() ?? label.extent
            // Swift Charts takes a label's height up to the next whole point (iOS 27, measured: labels in 8, 10, 11, 14
            // and 20 point type, lines 9.55 to 23.87 high, take 10, 12, 14, 17 and 24).
            let whole = { (height: Double) in (height - 1e-6).rounded(.up) }
            return max((label.spacing.y ?? 4) - 4, 0) + whole(extent) - whole(Self.labelFont.lineHeight) + givenTick
        }
        /// The longest tick it was given in points (`AxisTick(length: 10)`).
        private var givenTick = 0.0

        /// The decimals its numbers are written to, its step's.
        private var decimals = 0

        /// The marks at a value, the `index`th of `count` the axis shows (`AxisValue.index`, `.count`).
        /// Whether its marks write values (`AxisValueLabel`), as those at `value` do: an axis of lines alone takes no
        /// room for them, the plot reaching the chart's edge (iOS 27, measured: grid lines or ticks alone).
        func writesLabels(at value: Double) -> Bool {
            parts(at: value, index: 0, count: 1).contains { if case .label = $0 { true } else { false } }
        }

        func parts(at value: Double, index: Int, count: Int) -> [Part] {
            let mark = Mark(value: value, index: index, count: count)
            if let known = made[mark] { return known }
            // Each label where this axis stands its labels, its own or Swift Charts'.
            let placement = Placement(leading: leading, preset: preset, inside: inside)
            let parts = (written?(value, index, count) ?? standard(at: value)).map { part -> Part in
                switch part {
                case .label(var label):
                    label.placement = placement
                    return .label(label)
                case .tick(let line, let length?):
                    givenTick = max(givenTick, length)
                    return .tick(line, length: length)
                case .tick(let line, nil): return .tick(line, length: x ? 17 : 4)
                case .grid: return part
                }
            }
            if made.count > 2048 { made.removeAll() }
            made[mark] = parts
            return parts
        }

        // MARK: Swift Charts' own

        /// Swift Charts' default marks, measured from its charts (iOS 27): a gridline in tertiary label
        /// at half a point, dashed 2 on 2 up from a value on x (an `AxisGridLine()` or `AxisTick()` the
        /// card writes there too), date or number, and 17 points on down past
        /// the plot, solid across from one on y; the value in
        /// secondary label, caption 2 (11 points, measured beside `Text(…).font(.caption2)`), numbers grouped ("15,000"), dates by the unit they step by ("Oct 12", "Nov 2026").
        static let lineColor = ChartColor.chartLine
        static let labelColor = ChartColor.chartLabel

        /// The style of a label's text (`AxisValueLabel { Text("…").foregroundStyle(.secondary) }`) as Swift Charts
        /// draws it: a hierarchical one a share of the label's own color, as a mark's is of the accent (iOS 27,
        /// measured: `.primary` the label's, `.secondary` half of it, `.tertiary` a quarter), with its opacity; a
        /// color as it is. On the label itself it's a mark's (`EngineChart.markColor`: `.secondary` the accent's half).
        static func textColor(_ style: ChartValue?) -> ChartColor? {
            guard let (level, opacity) = EngineChart.hierarchy(style) else {
                return ChartValues.color(style).map { ChartColor($0) }
            }
            let share = [1, 0.5, 0.25, 0.18][level] * opacity
            guard share < 1 else { return labelColor }
            return labelColor.fading(to: share)
        }
        static var labelFont: ChartFont { .preferredFont(forTextStyle: .caption2) }

        private func standard(at value: Double) -> [Part] {
            let line = Line(width: 0.5, dash: x ? [2, 2] : [], color: Self.lineColor)
            // A dashed line on x goes on down beside its label; names stand in the middle of their band,
            // its lines at its edges.
            let written = text(value, format: format)
            let label: [Part] =
                written.isEmpty
                ? []
                : [
                    .label(
                        Label(
                            // Swift Charts' own on y aren't left out however close (iOS 27, measured: 0 to 4 in 62 points);
                            // on x, numbers and dates are cut short to their step instead.
                            text: written,
                            font: Self.labelFont,
                            color: Self.labelColor,
                            anchor: nil,
                            centered: x && !names.isEmpty,
                            apart: x && !names.isEmpty ? 4 : nil,
                            fits: x && names.isEmpty
                        )
                    )
                ]
            return [.grid(line)] + (x && preset != .inset ? [.tick(line, length: nil)] : []) + label
        }

        /// The value as Swift Charts writes it where the card gave no format: dates by the unit its
        /// marks step by.
        func text(_ value: Double, format: Date.FormatStyle? = nil) -> String {
            if !names.isEmpty { return names.indices.contains(Int(value)) ? names[Int(value)] : "" }
            // 0 bare, as Swift Charts writes it among 0.5, 1.0.
            guard dates else { return value.formatted(.number.precision(.fractionLength(value == 0 ? 0 : decimals)).rounded(rule: .toNearestOrEven)) }
            let date = Date(timeIntervalSince1970: value)
            if let format { return date.formatted(format) }
            return date.formatted(Self.format(for: unit, years: yearsOnMonths))
        }

        /// Whether months are written with their year: where the marks are months or longer; over days, weeks, bins
        /// or moments just the month (iOS 27, measured: 90 and 120 days, a 4 months' line, weekly bins).
        var yearsOnMonths = true

        /// Where the date marks are counted from: x's start, as the last asked for them.
        private var counted: Double?

        /// The calendar unit the marks step by.
        private var unit: Calendar.Component {
            switch values {
            case .stride(let unit, _): unit
            case .automatic(let count): AxisValues.stride(showing: visible, from: counted ?? 0, count: count ?? 4).0
            case .step, .listed: .day
            }
        }

        static func format(for unit: Calendar.Component, years: Bool = true) -> Date.FormatStyle {
            switch unit {
            case .second, .minute: .dateTime.hour().minute()
            case .hour: .dateTime.hour()
            case .month: years ? .dateTime.month(.abbreviated).year() : .dateTime.month(.abbreviated)
            case .year: .dateTime.year()
            default: .dateTime.month(.abbreviated).day()
            }
        }

        // MARK: As written

        /// The axis's `AxisMarks` as the card wrote them, nil where it wrote none (Swift Charts' own
        /// then). Each `AxisMarks` is an axis of its own, drawn in turn.
        static func written(
            ink: [Color]?,
            _ nodes: [ChartNode]?,
            dates: Bool,
            x: Bool,
            visible: Double,
            fonts: Font.Context,
            names: [String] = []
        ) -> [EngineAxis]? {
            guard let nodes else { return nil }
            return nodes.filter { $0.component == "AxisMarks" }.map { node in
                // Names: a mark at each band's edge, as Swift Charts' are; names written as its values don't choose
                // among them (iOS 27, macOS 27, measured: `values: ["b", "e"]` marks every name).
                let values =
                    names.isEmpty
                    ? ChartValues.axisValues(node.arguments["values"]) ?? .automatic(desiredCount: nil)
                    : .listed((0...names.count).map(Double.init))
                let axis = EngineAxis(values: values, dates: dates, x: x, visible: visible)
                axis.names = names
                axis.ink = ink
                if case .symbol(let position)? = node.arguments["position"] {
                    axis.leading = position.name == "leading"
                    axis.top = x && position.name == "top"
                }
                if case .symbol(let preset)? = node.arguments["preset"] { axis.preset = Preset(rawValue: preset.name) ?? .automatic }
                axis.format = ChartValues.dateFormat(node.arguments["format"])
                let read = { (value: Double) -> ChartValue in
                    if !names.isEmpty { return .string(names.indices.contains(Int(value)) ? names[Int(value)] : "") }
                    return dates ? .date(Date(timeIntervalSince1970: value)) : .number(value)
                }
                let marks: ((Double, Int, Int) -> [ChartNode])?
                if let perValue = node.layoutContent["content"] {
                    marks = { value, index, count in
                        perValue.marks(ChartAxisValue(value: read(value), index: index, count: count))
                    }
                } else if let nodes = node.content["content"], !nodes.isEmpty {
                    marks = { _, _, _ in nodes }
                } else {
                    marks = nil
                }
                if let marks {
                    axis.written = { [unowned axis] value, index, count in
                        marks(value, index, count).compactMap { axis.part($0, at: value, fonts: fonts) }
                    }
                }
                return axis
            }
        }

        /// One of an `AxisMarks`' marks at a value: `AxisGridLine`, `AxisTick`, `AxisValueLabel`, with
        /// `foregroundStyle` and, for a label, `font`.
        private func part(_ node: ChartNode, at value: Double, fonts: Font.Context) -> Part? {
            let arguments = node.arguments
            let style = node.modifiers.last { $0.name == "foregroundStyle" }?.arguments["style"]
            func line() -> Line {
                let stroke = ChartValues.strokeStyle(arguments["stroke"])
                return Line(
                    width: stroke.map { Double($0.lineWidth) } ?? 0.5, dash: stroke?.dash.map(Double.init) ?? (x ? [2, 2] : []),
                    color: EngineChart.markColor(style, ink: ink).map { ChartColor($0) } ?? Self.lineColor,
                    cap: stroke?.lineCap ?? .butt
                )
            }
            switch node.component {
            case "AxisGridLine": return .grid(line())
            case "AxisTick":
                // Unless given in points, as long as Swift Charts' own on x, down past the label.
                return .tick(line(), length: ChartValues.number(arguments["length"]).map(Double.init))
            case "AxisValueLabel":
                // Its text: given, or the `Text` it holds, with that text's font and style over its own.
                let held = node.content["content"]?.first { ChartValues.string($0.arguments["content"]) != nil }
                let text: String =
                    if let label = ChartValues.string(arguments["label"]) {
                        label
                    } else if let written = held.flatMap({ ChartValues.string($0.arguments["content"]) }) {
                        written
                    } else {
                        self.text(value, format: ChartValues.dateFormat(arguments["format"]))
                    }
                let modifiers = node.modifiers + (held?.modifiers ?? [])
                let color =
                    held?.modifiers.last { $0.name == "foregroundStyle" }.map { Self.textColor($0.arguments["style"]) }
                    ?? EngineChart.markColor(style, ink: ink).map { ChartColor($0) }
                var font = Self.labelFont
                let orientation: String? = if case .symbol(let symbol)? = arguments["orientation"] { symbol.name } else { nil }
                let turned = orientation == "vertical" ? 1 : orientation == "verticalReversed" ? -1 : 0
                let priority: Double =
                    if case .symbol(let greedy)? = arguments["collisionResolution"], greedy.name == "greedy" {
                        ChartValues.number(greedy.arguments["priority"]).map(Double.init) ?? 0
                    } else { 0 }
                let apart: Double? =
                    switch arguments["collisionResolution"] {
                    case .symbol(let greedy)? where greedy.name == "greedy":
                        ChartValues.number(greedy.arguments["minimumSpacing"]).map(Double.init) ?? 0
                    case .symbol?: nil
                    default: 4
                    }
                if #available(iOS 26, macCatalyst 26, macOS 26, watchOS 26, *),
                    let written = modifiers.last(where: { $0.name == "font" })
                        .flatMap({ ChartValues.font($0.arguments["font"]) })
                {
                    font = written.resolve(in: fonts).ctFont as ChartFont
                }
                return .label(
                    Label(
                        text: text, font: font, color: color ?? Self.labelColor,
                        anchor: ChartValues.unitPoint(arguments["anchor"]), centered: arguments["centered"]?.isTruthy ?? false,
                        spacing: (
                            ChartValues.number(arguments["horizontalSpacing"]).map(Double.init),
                            ChartValues.number(arguments["verticalSpacing"]).map(Double.init)
                        ),
                        turned: turned, apart: apart, priority: priority
                    )
                )
            default: return nil
            }
        }
    }
#endif
