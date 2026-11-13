#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI

    /// Where an engine chart's marks stand on screen now, told by the chart as it scrolls and rescales.
    /// Only the annotations over the chart read it, so a chart without any isn't held up by it.
    @MainActor @Observable final class EnginePlace {
        var geometry: PlotGeometry?
        /// Where the plot is in the chart: changing only as the chart's laid out, not as it scrolls, for
        /// what lines up with the plot around it (the axes' titles).
        var plot: CGRect?
        /// Where the engine's chart is in the whole chart, its titles and legend around it, for what's over it.
        var chart: CGRect?
    }

    /// A mark's `.annotation(position:alignment:spacing:overflowResolution:) { … }`, as the engine places it:
    /// what's written, beside the mark as Swift Charts puts it (docs/chart-engine.md §9.5).
    struct EngineAnnotation: Identifiable {
        /// What it stands beside: a point's symbol, a bar from its top to its base (as wide as `width` says of a
        /// band `band` long along x; none, 8 points), a place (a line's point, a rule up the plot), or a rule across
        /// it at its y, from `from` to `to` along x where it says (`RuleMark(xStart:xEnd:y:)`), else the plot's edges.
        enum Mark {
            case point(radius: Double)
            case bar(width: TileDrawing.BarWidth, band: Double, base: Double)
            case place
            case across(from: Double?, to: Double?)
            /// A bar along x (`BarMark(xStart:xEnd:y:height:)`): from its start to its end, `height` of its row.
            case row(from: Double, to: Double, height: TileDrawing.BarWidth)
            /// A rectangle from `from` to `to` along x (`RectangleMark(xStart:xEnd:yStart:yEnd:)`), from `base` up to
            /// its y; the plot's bottom and top where it gives none.
            case rect(from: Double, to: Double, base: Double?)
        }

        /// How it's kept in the chart one way (`overflowResolution`): as Swift Charts keeps it by itself, inside
        /// the chart (or its plot), or let out.
        enum Overflow: Equatable {
            case automatic
            case fit(plot: Bool)
            case disabled
        }

        var id: Int
        /// The mark it's of, as written.
        var node: ChartNodeID?
        /// Where the mark stands: x, in the middle of its band where it has one; y its top, nil for a rule up the
        /// plot (then the plot's top).
        var x: Double
        var y: Double?
        var position: String
        /// `alignment:` as shares of the mark's frame, 0 its leading (top) edge, 1 its trailing (bottom).
        var alignment = (x: 0.5, y: 0.5)
        var spacing: Double?
        var overflow = (x: Overflow.automatic, y: Overflow.automatic)
        var mark = Mark.place
        /// What it shows, drawn as written.
        var content: ChartViews?
        /// A point's `.symbol { … }`: its view over the point's middle, in the chart's ink where it says none.
        var symbol = false
        /// `annotationKnockout(width:)`: the chart's drawing cut out around it, `width` across its outline, as Health
        /// writes a value over its marks (HealthUI's `HKStringDrawing drawStrings:outlineWidth:outlineColor:context:`).
        var knockout: Double?

        /// The marks' annotations, in the order written.
        @MainActor static func of(_ marks: [ChartNode]) -> [EngineAnnotation] {
            ChartMarkFacts.fact(marks, "annotations") { found(marks) }
        }

        @MainActor private static func found(_ marks: [ChartNode]) -> [EngineAnnotation] {
            // Most charts have none: their names aren't numbered for them.
            let survey = ChartMarkFacts.survey(marks)
            guard survey.annotated || survey.symbolViews else { return [] }
            var found: [EngineAnnotation] = []
            /// The points' symbol views, under the annotations.
            var symbols: [EngineAnnotation] = []
            // Names numbered as they first come, along x and down y, as the chart numbers them (`EngineChart.drawn`).
            var columns: [String: Int] = [:]
            var rows: [String: Int] = [:]
            func name(_ node: ChartNode, _ key: String) -> String? {
                guard case .symbol(let symbol)? = node.arguments[key] else { return nil }
                if case .text(let text)? = Plots.datum(symbol.arguments["value"]) { return text }
                return nil
            }
            func number(_ nodes: [ChartNode]) {
                for node in nodes {
                    for key in ["x", "xStart", "xEnd"] {
                        if let text = name(node, key), columns[text] == nil { columns[text] = columns.count }
                    }
                    for key in ["y", "yStart", "yEnd"] {
                        if let text = name(node, key), rows[text] == nil { rows[text] = rows.count }
                    }
                    for children in node.content.values { number(children) }
                }
            }
            number(marks)
            func value(_ node: ChartNode, _ key: String) -> Double? {
                guard case .symbol(let symbol)? = node.arguments[key] else { return nil }
                // A bin: the middle of its band.
                if let (low, high) = Plots.binRange(symbol.arguments["value"]), let from = EngineChart.number(low),
                    let to = EngineChart.number(high)
                {
                    return (from + to) / 2
                }
                switch Plots.datum(symbol.arguments["value"]) {
                case .date(let date)?:
                    // At a unit, in the middle of its band (a plot's on its date, as its bar is centered there).
                    guard let unit = ChartValues.calendarComponent(symbol.arguments["unit"]),
                        !node.modifiers.contains(where: { $0.name == ChartNode.plotted }),
                        let band = Calendar.current.dateInterval(of: unit, for: date)
                    else { return date.timeIntervalSince1970 }
                    return band.start.timeIntervalSince1970 + band.duration / 2
                case .number(let number)?: return number
                // A name: the middle of its band along x, of its row down y (rows from the top).
                case .text(let text)?:
                    if key.hasPrefix("y") { return rows[text].map { Double(rows.count - $0) - 0.5 } }
                    return columns[text].map { Double($0) + 0.5 }
                default: return nil
                }
            }
            /// How long along x the band of a bar at `key` is: a name's 1, a calendar unit's its span; 0 for none.
            func band(_ node: ChartNode, _ key: String) -> Double {
                guard case .symbol(let symbol)? = node.arguments[key] else { return 0 }
                if let (low, high) = Plots.binRange(symbol.arguments["value"]), let from = EngineChart.number(low),
                    let to = EngineChart.number(high)
                {
                    return to - from
                }
                switch Plots.datum(symbol.arguments["value"]) {
                case .text?: return 1
                case .date(let date)?:
                    guard let unit = ChartValues.calendarComponent(symbol.arguments["unit"]),
                        !node.modifiers.contains(where: { $0.name == ChartNode.plotted })
                    else { return 0 }
                    return Calendar.current.dateInterval(of: unit, for: date)?.duration ?? 0
                default: return 0
                }
            }
            func overflow(_ value: ChartValue?) -> Overflow {
                guard case .symbol(let strategy)? = value else { return .automatic }
                switch strategy.name {
                case "disabled": return .disabled
                case "fit":
                    if case .symbol(let boundary)? = strategy.arguments["to"] {
                        return .fit(plot: boundary.name == "plot")
                    }
                    return .fit(plot: false)
                default: return .automatic
                }
            }
            func walk(_ nodes: [ChartNode]) {
                for node in nodes {
                    defer { for children in node.content.values { walk(children) } }
                    // A rule across the plot (`RuleMark(y:)`) has no x: its annotation by the rule, as Swift Charts puts
                    // it (iOS 27, measured: `.top`, `.leading` over its start).
                    let across = node.component == "RuleMark" && node.arguments["x"] == nil && value(node, "y") != nil
                    // A symbol's view: its middle over the point, even at the plot's edge (iOS 27, measured).
                    if node.component.hasSuffix("Mark"),
                        let view = node.modifiers.last(where: EngineChart.isSymbolView),
                        let x = value(node, "x"), let y = value(node, "y")
                    {
                        var made = EngineAnnotation(
                            id: 0,
                            x: x,
                            y: y,
                            position: "overlay",
                            spacing: 0,
                            content: view.views["content"]
                        )
                        (made.overflow, made.symbol) = ((.disabled, .disabled), true)
                        made.node = node.id
                        symbols.append(made)
                    }
                    // A bar along x from its start to its end: its annotation by the bar, as Swift Charts puts it.
                    let row: (Double, Double)? =
                        node.component == "BarMark" && node.arguments["x"] == nil
                        ? value(node, "xStart").flatMap { from in value(node, "xEnd").map { (from, $0) } } : nil
                    // A rectangle from its start to its end along x: its annotation by the rectangle, as Swift Charts
                    // puts it (iOS 27, measured: `.top` over it, `.bottom` under it, `.overlay` in it; kept in the plot,
                    // in it under its top where it reaches the plot's top).
                    let rect: (Double, Double)? =
                        node.component == "RectangleMark" && node.arguments["x"] == nil
                        ? value(node, "xStart").flatMap { from in value(node, "xEnd").map { (from, $0) } } : nil
                    guard node.component.hasSuffix("Mark"),
                        let annotation = node.modifiers.last(where: { $0.name == "annotation" }),
                        let x = value(node, "x") ?? (across ? value(node, "xStart") ?? 0 : nil) ?? row?.0
                            ?? rect.map({ ($0.0 + $0.1) / 2 })
                    else { continue }
                    let position: String =
                        if case .symbol(let symbol)? = annotation.arguments["position"] { symbol.name } else {
                            "automatic"
                        }
                    var made = EngineAnnotation(
                        id: found.count,
                        x: x,
                        y: value(node, "y") ?? value(node, "yEnd"),
                        position: position,
                        spacing: ChartValues.number(annotation.arguments["spacing"]).map(Double.init),
                        content: annotation.views["content"]
                    )
                    made.node = node.id
                    if let knockout = node.modifiers.last(where: { $0.name == "annotationKnockout" }) {
                        made.knockout = ChartValues.number(knockout.arguments["width"]).map(Double.init) ?? 8
                    }
                    if let alignment = ChartValues.alignment(annotation.arguments["alignment"]) {
                        let along: Double =
                            alignment.horizontal == .leading ? 0 : alignment.horizontal == .trailing ? 1 : 0.5
                        made.alignment = (
                            along, alignment.vertical == .top ? 0 : alignment.vertical == .bottom ? 1 : 0.5
                        )
                    }
                    if case .symbol(let resolution)? = annotation.arguments["overflowResolution"] {
                        made.overflow = (overflow(resolution.arguments["x"]), overflow(resolution.arguments["y"]))
                    }
                    switch node.component {
                    case "BarMark" where row != nil:
                        if let (from, to) = row {
                            made.mark = .row(from: from, to: to, height: ChartValues.markSize(node.arguments["height"]) ?? .ratio(0.7))
                        }
                    case "RectangleMark" where rect != nil:
                        if let (from, to) = rect {
                            made.y = [value(node, "yStart"), value(node, "yEnd")].compactMap { $0 }.max()
                            made.mark = .rect(from: from, to: to, base: [value(node, "yStart"), value(node, "yEnd")].compactMap { $0 }.min())
                            // Kept in the plot up and down even where it's let out (iOS 27, measured: `.top` with
                            // `overflowResolution: .init(y: .disabled)` on one reaching the plot's top is in it).
                            if made.overflow.y == .disabled { made.overflow.y = .automatic }
                        }
                    case "RuleMark" where across:
                        made.mark = .across(from: value(node, "xStart"), to: value(node, "xEnd"))
                    case "PointMark":
                        let size = node.modifiers.last { $0.name == "symbolSize" }
                            .flatMap { ChartValues.number($0.arguments["size"]) }.map(Double.init)
                        made.mark = .point(radius: size.map { ($0 / .pi).squareRoot() } ?? 4)
                    case "BarMark" where node.arguments["y"] != nil || node.arguments["yEnd"] != nil:
                        let along = band(node, "x")
                        let width = ChartValues.markSize(node.arguments["width"]) ?? (along > 0 ? .ratio(0.7) : .automatic)
                        made.mark = .bar(width: width, band: along, base: value(node, "yStart") ?? 0)
                    default: break
                    }
                    found.append(made)
                }
            }
            walk(marks)
            return (symbols + found).enumerated().map { index, annotation in
                var annotation = annotation
                annotation.id = index
                return annotation
            }
        }
    }

    /// The annotations over an engine chart, each where its mark stands now.
    struct EngineAnnotations: View {
        var annotations: [EngineAnnotation]
        var place: EnginePlace
        /// The color of marks that don't say theirs (`EngineChart.markColor(ink:)`): a symbol's view's, as Swift
        /// Charts colors one that says none (iOS 27, measured: not its mark's `foregroundStyle`).
        var ink: Color = .accentColor
        /// Each drawn as what's cut out around it (`knockout`), not as itself: its shape grown half its knockout every
        /// way, as stroking its outline that wide does.
        var halos = false

        var body: some View {
            if !annotations.isEmpty, let geometry = place.geometry {
                GeometryReader { space in
                    let chart = CGRect(origin: .zero, size: space.size)
                    // The plot as Swift Charts frames it, the room its x range leaves at its ends in it.
                    let plot = CGRect(
                        x: geometry.left - geometry.paddingStart,
                        y: geometry.top,
                        width: geometry.plot.width + geometry.paddingStart + geometry.paddingEnd,
                        height: geometry.plot.height
                    )
                    ZStack(alignment: .topLeading) {
                        ForEach(annotations) { annotation in
                            let at = geometry.point(x: annotation.x, y: annotation.y)
                            // A mark scrolled out of the plot takes its annotation with it (a rule across it stays).
                            let across = if case .across = annotation.mark { true } else { false }
                            if across || (at.x >= plot.minX - 0.5 && at.x <= plot.maxX + 0.5) {
                                let frame = Self.frame(annotation, at: at, geometry)
                                Placed(annotation: annotation, frame: frame, plot: plot, chart: chart) {
                                    if halos {
                                        Self.halo(annotation)
                                    } else if annotation.symbol {
                                        HeldViews(views: annotation.content).fixedSize().foregroundStyle(ink)
                                    } else if Self.offersMark(annotation) {
                                        HeldViews(views: annotation.content)
                                    } else {
                                        HeldViews(views: annotation.content).fixedSize()
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }

        /// Whether it's offered its mark's room (`Placed`): in a bar or a rectangle (`.overlay`), as Swift Charts offers
        /// it; else it's as big as it is.
        nonisolated static func offersMark(_ annotation: EngineAnnotation) -> Bool {
            guard annotation.position == "overlay" else { return false }
            switch annotation.mark {
            case .bar, .row, .rect: return true
            case .point, .place, .across: return false
            }
        }

        /// Where the mark is on screen: a point's symbol, a bar from its top to its base, else its place.
        static func frame(_ annotation: EngineAnnotation, at: CGPoint, _ geometry: PlotGeometry) -> CGRect {
            switch annotation.mark {
            case .point(let radius):
                return CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius)
            case .bar(let width, let band, let base):
                let wide = width.points(slot: band > 0 ? band * geometry.pitch : 8)
                let foot = geometry.point(x: annotation.x, y: base).y
                return CGRect(x: at.x - wide / 2, y: min(at.y, foot), width: wide, height: abs(foot - at.y))
            case .place:
                return CGRect(origin: at, size: .zero)
            case .row(let from, let to, let height):
                let (left, right) = (geometry.point(x: from, y: nil).x, geometry.point(x: to, y: nil).x)
                // Where its bar is drawn (`TileDrawing.rowsPath`): in the middle of its row a unit high, under the room
                // for its name.
                let middle = annotation.y ?? 0.5
                let top = geometry.point(x: from, y: middle + 0.5).y + geometry.rowLabel
                let bottom = geometry.point(x: from, y: middle - 0.5).y
                let thick = abs(height.points(slot: bottom - top))
                return CGRect(x: min(left, right), y: (top + bottom - thick) / 2, width: abs(right - left), height: thick)
            case .rect(let from, let to, let base):
                let (left, right) = (geometry.point(x: from, y: nil).x, geometry.point(x: to, y: nil).x)
                let top = annotation.y.map { geometry.point(x: from, y: $0).y } ?? geometry.top
                let foot = base.map { geometry.point(x: from, y: $0).y } ?? geometry.top + geometry.plot.height
                return CGRect(x: min(left, right), y: min(top, foot), width: abs(right - left), height: abs(foot - top))
            case .across(let from, let to):
                let left = from.map { geometry.point(x: $0, y: nil).x } ?? geometry.left - geometry.paddingStart
                let right =
                    to.map { geometry.point(x: $0, y: nil).x } ?? geometry.left + geometry.plot.width + geometry.paddingEnd
                return CGRect(x: left, y: at.y, width: max(right - left, 0), height: 0)
            }
        }

        /// What's cut out around an annotation: its views drawn again at points around a circle half its knockout
        /// round, and around smaller ones in it, so the strokes of its letters grow solid that far every way. Its size
        /// its views', so it's placed where they are.
        @ViewBuilder static func halo(_ annotation: EngineAnnotation) -> some View {
            let reach = (annotation.knockout ?? 0) / 2
            let offsets: [CGSize] = [CGSize.zero] + [1.0, 2.0 / 3, 1.0 / 3].flatMap { share in
                let count = share == 1 ? 16 : share > 0.5 ? 12 : 8
                return (0..<count).map { index in
                    let angle = Double(index) / Double(count) * 2 * .pi
                    return CGSize(width: cos(angle) * reach * share, height: sin(angle) * reach * share)
                }
            }
            ZStack {
                ForEach(offsets.indices, id: \.self) { index in
                    HeldViews(views: annotation.content).fixedSize().offset(offsets[index])
                }
            }
        }

        /// An annotation beside its mark as its position and alignment say, kept in the chart as Swift Charts keeps
        /// it (`placed`): placed as it's laid out, its size known then, so it's drawn where it goes at once (an image
        /// too, drawn in one pass).
        struct Placed: Layout {
            var annotation: EngineAnnotation
            var frame: CGRect
            var plot: CGRect
            var chart: CGRect

            func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
                proposal.replacingUnspecifiedDimensions()
            }

            func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
                // In its mark (`.overlay`, by a bar or a rectangle), it's offered the mark less `spacing` (4) all round,
                // as Swift Charts offers it (iOS 27, measured: in a bar 60 points square a `Color` is 52 square); by its
                // side, nothing (a `Color` is 10 square).
                let gap = annotation.spacing ?? 4
                var offered = ProposedViewSize.unspecified
                if EngineAnnotations.offersMark(annotation) {
                    offered = ProposedViewSize(width: max(frame.width - 2 * gap, 0), height: max(frame.height - 2 * gap, 0))
                }
                for subview in subviews {
                    let size = subview.sizeThatFits(offered)
                    let origin = Self.placed(annotation, size: size, frame: frame, plot: plot, chart: chart)
                    subview.place(
                        at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                        proposal: ProposedViewSize(size)
                    )
                }
            }

            /// Where Swift Charts puts an annotation `size` big by a mark in `frame` (iOS 27, measured, docs/chart-engine.md
            /// §9.5): `spacing` (4) off the frame's side the position names, aligned along it as `alignment` says (inside
            /// it, 4 in from its edges, for `.overlay`). By a point: 5.67 from its middle across and above, 5.33 below;
            /// at a corner its edge 0.67 off the point's middle up or down; `.overlay` and `.automatic` are `.trailing`
            /// (by a bar `.automatic` is `.top`). Left to Swift Charts, one that runs out a corner's way turns to the
            /// other side, out the chart along x for `.leading` and `.trailing`; across its side, it's kept in the plot
            /// (a bar's down the chart); one by a point that then covers it stands beside it, inward.
            static func placed(
                _ annotation: EngineAnnotation,
                size: CGSize,
                frame mark: CGRect,
                plot: CGRect,
                chart: CGRect
            )
                -> CGPoint
            {
                let (width, height) = (size.width, size.height)
                let gap = annotation.spacing ?? 4
                var frame = mark
                var position = annotation.position
                var point: CGPoint?
                if case .point(let radius) = annotation.mark {
                    point = CGPoint(x: mark.midX, y: mark.midY)
                    // Its annotations stand as by a frame 1.67 out from its middle (1.33 below it).
                    let (out, under) = (min(1.67, radius), min(1.33, radius))
                    frame = CGRect(x: mark.midX - out, y: mark.midY - out, width: 2 * out, height: out + under)
                    if position == "overlay" || position == "automatic" { position = "trailing" }
                }
                if position == "automatic" { position = "top" }
                let side: (x: Int, y: Int) =
                    switch position {
                    case "top": (0, -1)
                    case "bottom": (0, 1)
                    case "leading": (-1, 0)
                    case "trailing": (1, 0)
                    case "topLeading": (-1, -1)
                    case "topTrailing": (1, -1)
                    case "bottomLeading": (-1, 1)
                    case "bottomTrailing": (1, 1)
                    default: (0, 0)
                    }
                let inside = side == (0, 0)
                func across(_ way: Int) -> Double {
                    switch way {
                    case -1: return frame.minX - gap - width
                    case 1: return frame.maxX + gap
                    default:
                        let room = inside ? gap : 0
                        return frame.minX + room + (frame.width - 2 * room - width) * annotation.alignment.x
                    }
                }
                func down(_ way: Int) -> Double {
                    // At a point's corner, up or down from its middle by 0.67 whatever the spacing.
                    if let point, side.x != 0, way != 0 { return way < 0 ? point.y - 0.67 - height : point.y + 0.67 }
                    switch way {
                    case -1: return frame.minY - gap - height
                    case 1: return frame.maxY + gap
                    default:
                        let room = inside ? gap : 0
                        return frame.minY + room + (frame.height - 2 * room - height) * annotation.alignment.y
                    }
                }
                var origin = CGPoint(x: across(side.x), y: down(side.y))
                func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
                    min(max(value, low), max(high, low))
                }
                switch annotation.overflow.x {
                case .disabled: break
                case .fit(let inPlot):
                    let bounds = inPlot ? plot : chart
                    origin.x = clamp(origin.x, bounds.minX, bounds.maxX - width)
                case .automatic:
                    if side.x != 0 {
                        if origin.x < chart.minX - 0.5 || origin.x + width > chart.maxX + 0.5 {
                            origin.x = across(-side.x)
                        }
                    } else {
                        origin.x = clamp(origin.x, plot.minX, plot.maxX - width)
                    }
                }
                switch annotation.overflow.y {
                case .disabled: break
                case .fit(let inPlot):
                    let bounds = inPlot ? plot : chart
                    origin.y = clamp(origin.y, bounds.minY, bounds.maxY - height)
                case .automatic:
                    if side.x != 0, side.y != 0 {
                        if origin.y < plot.minY - 0.5 || origin.y + height > plot.maxY + 0.5 {
                            origin.y = down(-side.y)
                        }
                    } else {
                        let bounds = point == nil ? chart : plot
                        origin.y = clamp(origin.y, bounds.minY, bounds.maxY - height)
                    }
                }
                // Kept where it covers its point: beside it, inward.
                if let point, annotation.overflow == (.automatic, .automatic),
                    CGRect(origin: origin, size: size).intersects(mark.insetBy(dx: 0.5, dy: 0.5))
                {
                    origin.x = point.x < plot.midX ? frame.maxX + gap : frame.minX - gap - width
                }
                return origin
            }
        }
    }

    /// The chart's own drawing (its marks, its axes) cut out around its annotations that say so
    /// (`annotationKnockout(width:)`), as Health clears what it drew around a value it writes over its marks before
    /// writing it; the annotations themselves drawn over, uncut.
    struct EngineKnockouts: ViewModifier {
        var annotations: [EngineAnnotation]
        var place: EnginePlace

        func body(content: Content) -> some View {
            let knocked = annotations.filter { $0.knockout != nil }
            if knocked.isEmpty {
                content
            } else {
                // Shown everywhere else, past the chart's frame too (a label over its edge), but where they cut.
                content.mask {
                    EngineAnnotations(annotations: knocked, place: place, halos: true)
                        .blendMode(.destinationOut)
                        .background { Rectangle().padding(-1000) }
                        .compositingGroup()
                }
            }
        }
    }
#endif
