#if canImport(UIKit) && !os(watchOS)
    package import ChartEngine
    import QuartzCore
    import SwiftUI
    package import UIKit

    /// A chart the engine draws, scrolling through all of its series
    /// (docs/chart-engine.md §6), as Health's interactive chart does: a scroll
    /// view for the finger, a tile a screen wide for each stretch shown and one
    /// either side (its marks a shape layer the render server rasterizes, its
    /// time labels and their gridlines), the scale on the right standing still,
    /// the y axis moving to what's shown once scrolling stops, and a touch held
    /// on it picking a value. The first cut, to measure against Swift Charts;
    /// the card language doesn't reach it yet.
    package final class EngineChartView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        package typealias Mark = PlotLayer.Kind

        typealias Layer = ChartSeries

        /// Where a series comes from a block at a time as the chart scrolls (docs/chart-engine.md §5),
        /// rather than all of it at once: the blocks, how far back it goes, and what loads one, from and
        /// to in seconds since 1970.
        package struct Source: Sendable {
            package var plan: BlockPlan
            package var earliest: Double
            package var load: Load

            package init(plan: BlockPlan, earliest: Double, load: Load) {
                (self.plan, self.earliest, self.load) = (plan, earliest, load)
            }

            /// How a block is had: loaded here, its points given back; or asked for, its points coming
            /// later by `provide`, as a card's do once the tool's answer is in its state and drawn as marks.
            package enum Load: Sendable {
                case points(@Sendable (_ from: Double, _ to: Double) async throws -> SeriesColumns)
                case asked(@MainActor @Sendable (_ block: Int, _ from: Double, _ to: Double) -> Void)
            }
        }

        /// What it draws, one over the other. The first is the series a summary and a pick read, and the
        /// one a source's blocks load into.
        private(set) var layers: [Layer]
        /// The first layer's series, or with a source the blocks loaded so far, put together.
        var series: SeriesColumns { layers.first?.top ?? SeriesColumns(x: [], y: []) }
        let source: Source?
        /// The layers thinned for drawing, worked out off the main thread as the chart opens and as
        /// blocks come; nothing is drawn until they're here.
        private var plots: [PlotLayer] = []
        private var thinned = false
        /// How the first layer is drawn: what a pick and a swipe go by.
        var mark: Mark { layers.first?.mark ?? .line }
        /// How much of x shows at once (a month of days), in seconds.
        package private(set) var visible: Double
        /// For a chart that doesn't scroll: x reaches from the first bar's edge to the last's, as Swift
        /// Charts' does, worked out for the plot's width as it's laid out.
        /// A label running past the chart's edge is written all the same (marks one by one at a calendar unit).
        var keepsLastLabel = false

        var fitsEnds = false {
            // Its end bars stand half out past the plot, as Swift Charts' do.
            didSet { clipPlot() }
        }
        /// Scrolling, bars a unit long stand centered on their value, x reaching from the first's middle to the
        /// last's, as Swift Charts' do (iOS 27, measured); else in their slot, as Health's.
        var centersBars = false
        /// Where a swipe comes to rest, as the card says (`chartScrollTargetBehavior`); nil, where it coasts to, as
        /// Swift Charts' (iOS 27, measured: let go still, it stays put).
        package var scrollTarget: ChartScrollTarget?
        /// Where what's shown started as the finger came down, for a page at a time.
        private var dragFrom = 0.0
        /// Marks drawn whole past the plot's edges, as Swift Charts draws a chart that doesn't scroll.
        var unclipped = false {
            didSet {
                clipPlot()
                placePlot()
            }
        }
        private var color: UIColor { layers.first?.color ?? .tintColor }
        /// How the y scale reaches: as the card set it (`chartYScale(domain:)`), else over everything, with 0
        /// where `includesZero`, as Swift Charts' (iOS 27, measured: a scrolling chart's y stays 0 to 8 wherever
        /// it's scrolled). A scale that follows what's shown, as Health's, is the card's: it sets the domain
        /// from what it's shown (`setYDomain`).
        private(set) var yDomain: ClosedRange<Double>?
        var includesZero = false
        /// Where the shown stretch starts when the chart opens; nil opens on the latest.
        private var opening: Double?
        /// What's shown: from and to, whether it's the latest stretch, whether the blocks it reaches into
        /// have all come, and the points loaded in it.
        package struct Shown {
            package var from: Double
            package var to: Double
            package var latest: Bool
            package var complete: Bool
            package var x: ArraySlice<Double>
            package var y: ArraySlice<Double>
        }
        /// Told what's shown each time it moves, when the chart opens and when blocks come, for a summary over it
        /// and a scale a card sets from it.
        package var onShown: ((Shown) -> Void)?
        private var shown: (slot: Date, latest: Bool)?
        /// What's shown now, from the slot edge nearest its start, and whether it's the latest stretch.
        var showing: (from: Double, to: Double, latest: Bool)? {
            shown.map { ($0.slot.timeIntervalSince1970, $0.slot.timeIntervalSince1970 + visible, $0.latest) }
        }
        private let calendar = Calendar.current

        private let scroller = UIScrollView()
        /// What the marks are drawn on where the chart doesn't scroll along x: a plain view where the scroll view
        /// would be, as far along as it says. A scroll view in a list is one more the list tells of its geometry
        /// each frame it scrolls, and one made is costly: a chart that doesn't scroll has none on the screen.
        private let still = UIView()
        /// Whether it scrolls along x: a card's chart where it says so (`chartScrollableAxes`), one with a source.
        private var scrolls: Bool { !unclipped || source != nil }
        private var plotView: UIView { scrolls ? scroller : still }

        /// The marks on the scroll view where it scrolls, else on the plain view, in its place among its views.
        private func placePlot() {
            let view = plotView
            guard content.superlayer !== view.layer else { return }
            let other = view === scroller ? still : scroller
            if other.superview === self {
                insertSubview(view, aboveSubview: other)
                other.removeFromSuperview()
            } else {
                insertSubview(view, at: 0)
            }
            view.layer.addSublayer(content)
            followScroller()
        }

        private func clipPlot() {
            scroller.clipsToBounds = !(fitsEnds || unclipped)
            still.clipsToBounds = scroller.clipsToBounds
        }

        /// The plain view where the scroll view is and as far along.
        private func followScroller() {
            guard !scrolls else { return }
            still.frame = scroller.frame
            still.bounds.origin = scroller.contentOffset
        }

        /// Whether a finger moves it or it still coasts or bounces.
        var moving: Bool { scroller.isTracking || scroller.isDragging || scroller.isDecelerating }
        private let content = CALayer()
        private var tiles: [Int: Tile] = [:]
        /// The scale's lines across the chart and their values on the right, by value.
        private var ticks: [Double: (line: CAShapeLayer, label: UILabel)] = [:]
        /// The y scale now, bottom to top, and what x spans.
        private var scale = (low: 0.0, high: 1.0)
        /// How far x reaches: the series' first and last, or the source's; a card's widens as it loads.
        private var start: Double
        private var end: Double
        /// Whether x reaches anywhere yet: a card's chart opens empty, its points and extent to come.
        private var reached: Bool
        /// How wide the values on the right are given: the widest of them and a gap, as Swift Charts makes
        /// room for its axis labels, up to a whole point, however narrow (iOS 27, measured: "1" takes 10, 9 at 10
        /// points); only ever widening, so the plot doesn't jump back and forth as values change. The first scale
        /// sets it before anything is drawn.
        private var scaleWidth = 0.0
        /// Where it showed from when the scale widened, kept as the plot narrows.
        private var keeping: Double?
        /// Under the plot for the x axis's labels: Swift Charts' caption and its gap (iOS 27, measured 18
        /// under numbers, dates and names alike).
        static let axisHeight = PlotScene.axisHeight
        /// A core animation shadow's radius for SwiftUI's `shadow(radius:)` and `blur(radius:)`.
        static let shadowSpread = PlotScene.shadowSpread
        /// `chartYScale(type:)`: the layers' y values come warped, the scale over them; the axis's values
        /// are the values themselves, set where they warp to.
        var yWarp: ScaleWarp?
        /// `chartXScale(type:)`, the same along x: its start and end and the layers' x come warped.
        var xWarp: ScaleWarp?
        /// `chartXScale(range:)`, `chartYScale(range:)`: room at the plot's start and end in points, the marks
        /// drawn inside it, the plot's lines and the axis's values still the plot's width.
        var xPadding = (0.0, 0.0)
        var yPadding = (0.0, 0.0)
        /// The scale before `yPadding` widens it: the axis's values are among these.
        private var core = (low: 0.0, high: 1.0)
        /// What VoiceOver reads of the marks (Swift Charts' grouping), and the elements made of it.
        /// Worked out when VoiceOver first asks (`speak`): a chart of many marks needn't group them to open.
        var speak: (@MainActor () -> Spoken)? {
            didSet { (made, speaking) = (nil, nil) }
        }
        private var made: Spoken?
        var spoken: Spoken {
            if let made { return made }
            let spoken = speak?() ?? Spoken()
            made = spoken
            return spoken
        }
        private var speaking: (elements: [UIAccessibilityElement], key: [Double])?

        package override var isAccessibilityElement: Bool {
            get { false }
            set {}
        }

        package override var accessibilityContainerType: UIAccessibilityContainerType {
            get { .semanticGroup }
            set {}
        }

        /// The marks, not the axes' values: Swift Charts gives VoiceOver its marks alone.
        package override var accessibilityElements: [Any]? {
            get {
                let key = [start, end, Double(ticks.count)]
                if let speaking, speaking.key == key { return speaking.elements }
                let elements = speakingElements()
                speaking = (elements, key)
                return elements
            }
            set {}
        }

        /// Its axes' marks: the card's `AxisMarks`, else Swift Charts' own (docs/chart-engine.md §9.3).
        /// Set before it's laid out.
        lazy var xAxes = [EngineAxis(values: .automatic(desiredCount: nil), dates: true, x: true, visible: visible)]
        lazy var yAxes = [EngineAxis(values: .automatic(desiredCount: nil), dates: false, x: false, visible: visible)]

        /// A stretch a screen wide: each layer's marks, and its time labels with their gridlines.
        struct Tile {
            let layer: CALayer
            var marks: [CAShapeLayer]
            /// Where marks blend (`blendMode(_:)`), the picture they're drawn in (`MarksLayer.Group`).
            var group: CALayer?
        }

        package convenience init(
            series: SeriesColumns = SeriesColumns(x: [], y: []),
            source: Source? = nil,
            mark: Mark,
            visible: Double,
            color: UIColor,
            opening: Double? = nil
        ) {
            let layer = Layer(mark: mark, color: color, top: series)
            self.init(layers: [layer], source: source, visible: visible, opening: opening)
        }

        /// Its scroll view, let go of after it (autoreleased), told it's gone: else it asks it as it goes.
        isolated deinit {
            scroller.delegate = nil
        }

        init(layers: [Layer], source: Source? = nil, visible: Double, opening: Double? = nil) {
            self.layers = layers
            self.source = source
            self.visible = visible
            self.opening = opening
            let xs = layers.filter { $0.mark != .levels }.flatMap(\.top.x)
            reached = source != nil || !xs.isEmpty
            if let source {
                start = source.earliest
                end = source.plan.end
            } else {
                let slot = layers.map { if case .bars(let slot) = $0.mark { slot } else { 0 } }.max() ?? 0
                start = xs.min() ?? 0
                end = (xs.max() ?? 0) + slot
            }
            super.init(frame: .zero)
            scroller.delegate = self
            scroller.showsHorizontalScrollIndicator = false
            placePlot()
            hold.addTarget(self, action: #selector(held(_:)))
            hold.minimumPressDuration = 0.15
            hold.delegate = self
            addGestureRecognizer(hold)
            yScrolling.chart = self
            yScroller.delegate = yScrolling
            yScroller.isUserInteractionEnabled = false
            yScroller.showsVerticalScrollIndicator = false
            yScroller.bounces = false
            if source != nil || layers.allSatisfy({ $0.top.count == 0 }) {
                // Laid out at once, empty: its blocks asked for as it is, a card's points to come.
                plots = Self.plots(layers)
                thinned = true
            } else {
                Task { [layers = Self.sendable(layers)] in
                    let plots = await Task.detached(priority: .userInitiated) { Self.plots(layers) }.value
                    self.plots = plots
                    thinned = true
                    laidOut = .zero
                    setNeedsLayout()
                }
            }
        }

        required init?(coder: NSCoder) { nil }

        /// What thinning a layer needs, without its color.
        typealias Columns = (
            mark: Mark, top: SeriesColumns, base: SeriesColumns?, look: PlotLayer.Look
        )

        nonisolated static func sendable(_ layers: [Layer]) -> [Columns] {
            layers.map { ($0.mark, $0.top, $0.base, $0.look) }
        }

        nonisolated static func plots(_ layers: [Columns]) -> [PlotLayer] {
            layers.map {
                PlotLayer(
                    kind: $0.mark, top: $0.top, base: $0.base, look: $0.look
                )
            }
        }

        @MainActor static func plots(_ layers: [Layer]) -> [PlotLayer] { plots(sendable(layers)) }

        /// The chart as it now holds and lays out: where its plot stands, its scale, its axes' and marks' drawing.
        private var scene: PlotScene {
            var scene = PlotScene(
                layers: layers,
                plots: plots,
                xAxes: xAxes,
                yAxes: yAxes,
                bounds: bounds.size,
                start: start,
                end: end,
                visible: visible,
                scale: scale,
                core: core,
                scaleWidth: scaleWidth,
                traits: ChartTraits(collection: traitCollection)
            )
            (scene.xLabeled, scene.yLabeled, scene.axisDrop) = (xLabeled, yLabeled, axisDrop)
            (scene.xPadding, scene.yPadding, scene.xWarp, scene.yWarp) = (xPadding, yPadding, xWarp, yWarp)
            (scene.yDomain, scene.includesZero, scene.yWindow) = (yDomain, includesZero, yWindow)
            (scene.fitsEnds, scene.centersBars, scene.keepsLastLabel) = (fitsEnds, centersBars, keepsLastLabel)
            (scene.unclipped, scene.scaled) = (unclipped, scaled)
            return scene
        }

        /// Set up as `setup` says, but for its layers, which come by `replace`.
        func configure(_ setup: PlotScene.Setup) {
            setYDomain(setup.yDomain, animated: false)
            (yWindow, yOpening, yWarp, xWarp) = (setup.yWindow, setup.yOpening, setup.yWarp, setup.xWarp)
            (xPadding, yPadding, xAxes, yAxes) = (setup.xPadding, setup.yPadding, setup.xAxes, setup.yAxes)
            (includesZero, scrollTarget, centersBars) = (setup.includesZero, setup.scrollTarget, setup.centersBars)
            (fitsEnds, keepsLastLabel, unclipped) = (setup.fitsEnds, setup.keepsLastLabel, setup.unclipped)
        }

        /// Where the marks are drawn: the plot inside its x padding.
        private var plotSize: CGSize { scene.plotSize }
        /// Whether the axes write values, as laid out; axes of lines alone take no room for them.
        private var xLabeled = true
        private var yLabeled = true
        /// How much more x's marks take than Swift Charts' own, worked out as the chart's laid out for what's shown.
        private var axisDrop = 0.0
        /// Where the plot starts down the chart: under x's marks where they stand over it (`position: .top`).
        private var plotTop: Double { scene.plotTop }
        /// The plot's width, its lines across it.
        private var plotWidth: Double { scene.plotWidth }
        /// Points along x for one second of it.
        private var pitch: Double { scene.pitch }
        /// Where the plot starts across the chart: after the y axis's values where they're on the
        /// leading side (`AxisMarks(position: .leading)`), else at its edge.
        private var plotX: Double { scene.plotX }

        /// The size the tiles were laid out for: laid out again only when it changes, so a layout pass
        /// (SwiftUI's, a label's) neither rebuilds them nor cuts short the scale's animation.
        private var laidOut = CGSize.zero

        package override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != laidOut, thinned else { return }
            let took = Lab.started()
            laidOut = bounds.size
            if let fit = scene.fittedEnds { (start, end, visible) = (fit.0, fit.1, fit.1 - fit.0) }
            // Axes of lines alone leave the plot the room their values would take.
            (axisDrop, xLabeled, yLabeled) = scene.fitted
            let size = plotSize
            let atEnd = scroller.contentSize.width == 0
            placing = true
            scroller.frame = CGRect(x: plotX + xPadding.0, y: 0, width: size.width, height: bounds.height)
            // Scrolling along y, its values are cut off at the plot's bottom, as Swift Charts' are.
            yLabels.frame = CGRect(x: 0, y: 0, width: bounds.width, height: yWindow == nil ? bounds.height : plotTop + size.height)
            yLabels.clipsToBounds = yWindow != nil
            yScroller.frame = CGRect(x: plotX, y: plotTop, width: size.width, height: size.height)
            scroller.contentSize = CGSize(width: (end - start) * pitch, height: bounds.height)
            content.frame = CGRect(origin: .zero, size: scroller.contentSize)
            // A chart opens where it's asked to (`chartScrollPosition`), else at its start, as Swift Charts' does
            // (iOS 27, measured).
            if atEnd {
                let last = max(scroller.contentSize.width - size.width, 0)
                scroller.contentOffset.x = opening.map { min(max(($0 + shift - start) * pitch, 0), last) } ?? 0
            } else if let keeping {
                scroller.contentOffset.x = max((keeping - start) * pitch, 0)
            }
            keeping = nil
            placing = false
            followScroller()
            tiles.values.forEach { $0.layer.removeFromSuperlayer() }
            tiles = [:]
            // The scale's lines span the plot: drawn again for its width.
            for tick in ticks.values {
                tick.line.removeFromSuperlayer()
                tick.label.removeFromSuperview()
            }
            ticks = [:]
            setScale()
            placeYScroller()
            updateTiles()
            tellShown()
            fetch()
            tellGeometry()
            Lab.note("layout", since: took)
        }

        // MARK: Scrolling along y

        /// How much of y shows at once, scrolling along it (`chartScrollableAxes(.vertical)`,
        /// `chartYVisibleDomain(length:)`); nil, all of it.
        var yWindow: Double? {
            didSet {
                // The scroll view's own pan, on the whole chart: the platform's drag and coasting.
                let pan = yScroller.panGestureRecognizer
                if yWindow != nil, pan.view !== self { addGestureRecognizer(pan) }
                if yWindow == nil, pan.view === self { removeGestureRecognizer(pan) }
                // Among its views only where it scrolls along y, as the scroll view along x.
                if yWindow != nil, yScroller.superview == nil { addSubview(yScroller) }
                if yWindow == nil, yScroller.superview != nil { yScroller.removeFromSuperview() }
            }
        }
        /// Where what shows along y opens, as its top in y's values; nil, at the top, as Swift Charts' does.
        var yOpening: Double?
        /// Scrolled along y: the top of what shows now, in y's values.
        var onScrollY: ((Double) -> Void)?
        /// How far down from y's top what shows starts, in y's values.
        private var yShift = 0.0
        /// The whole of y, its top what the window's measured down from.
        private var yWhole: (low: Double, high: Double) = (0, 1)
        /// Scrolls along y, unseen: how far down it's scrolled is how far down y shows (`yShift`).
        private let yScroller = UIScrollView()
        private let yScrolling = YScrolling()
        /// Set while the y scroller is put where y shows: not a scroll.
        private var yPlacing = false
        /// y's values, over the scroller's marks' layer and under the marks.
        private let yLabels = UIView()

        private final class YScrolling: NSObject, UIScrollViewDelegate {
            weak var chart: EngineChartView?
            func scrollViewDidScroll(_ scrollView: UIScrollView) { chart?.scrolledY() }
        }

        /// `whole` cut to the window that shows, kept inside it.
        private func windowed(_ whole: (low: Double, high: Double)) -> (low: Double, high: Double) {
            guard let yWindow, whole.high - whole.low > yWindow else { return whole }
            yWhole = whole
            if let top = yOpening {
                yShift = whole.high - top
                yOpening = nil
            }
            guard let cut = scene.windowed(whole, shift: yShift) else { return whole }
            yShift = cut.shift
            return cut.scale
        }

        /// y's values a point of the plot's height covers.
        private var yPerPoint: Double { (yWindow ?? 0) / max(plotSize.height, 1) }

        /// The y scroller as tall as all of y at the plot's height for the window, scrolled down as far as y shows.
        private func placeYScroller() {
            guard let yWindow else { return }
            yPlacing = true
            let height = plotSize.height
            yScroller.contentSize = CGSize(
                width: yScroller.bounds.width, height: height * max(yWhole.high - yWhole.low, yWindow) / yWindow
            )
            yScroller.contentOffset.y = yShift / max(yPerPoint, .leastNonzeroMagnitude)
            yPlacing = false
        }

        fileprivate func scrolledY() {
            guard !yPlacing else { return }
            moveY(to: yScroller.contentOffset.y * yPerPoint)
        }

        /// Shows y from `shift` down from its top: the marks drawn again where they now stand, y's lines and values
        /// with them.
        private func moveY(to shift: Double) {
            guard let yWindow, scaled else { return }
            yShift = min(max(shift, 0), yWhole.high - yWhole.low - yWindow)
            scale = padded(windowed(yWhole))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (index, tile) in tiles { repath(tile, index) }
            CATransaction.commit()
            UIView.performWithoutAnimation { layoutScale(from: scale) }
            tellGeometry()
            onScrollY?(yWhole.high - yShift)
        }

        /// How far along a value's drawn from where it reads: half a bar's slot where bars stand centered.
        private var shift: Double { scene.shift }

        // MARK: Tiles

        private var shownRange: (Double, Double) {
            let from = start + scroller.contentOffset.x / pitch
            return (from, from + visible)
        }

        /// Each layer's marks in the tile drawn again with what's loaded, on the scale now.
        private func repath(_ tile: Tile, _ index: Int) {
            let scene = scene
            for (layer, marks) in tile.marks.enumerated() { marks.path = scene.path(of: index, layer: layer) }
            tile.group?.setNeedsDisplay()
        }

        private func updateTiles() {
            let wanted = Set(scene.tiles(at: scroller.contentOffset.x))
            for (index, tile) in tiles where !wanted.contains(index) {
                tile.layer.removeFromSuperlayer()
                tiles[index] = nil
            }
            // Drawn where they are, not moved there.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for index in wanted where tiles[index] == nil {
                let took = Lab.started()
                defer { Lab.note("tile", since: took) }
                let tile = makeTile(index)
                content.addSublayer(tile.layer)
                tiles[index] = tile
            }
            CATransaction.commit()
        }

        private func makeTile(_ index: Int) -> Tile {
            let scene = scene
            let width = scene.plotSize.width
            let layer = CALayer()
            layer.frame = CGRect(x: Double(index) * width, y: 0, width: width, height: bounds.height)
            let traits = traitCollection
            // The x axes' marks at their values in the tile: gridlines and ticks a shape layer for each
            // stroke, labels over them.
            let axis = scene.xMarks(tile: index)
            for words in axis.words { layer.addSublayer(Self.text(words, traits: traits)) }
            for (line, gridPath) in axis.strokes {
                let grid = CAShapeLayer()
                grid.strokeColor = line.color.resolvedColor(with: traits).cgColor
                grid.lineWidth = line.width
                grid.lineDashPattern = line.dash.isEmpty ? nil : line.dash.map { NSNumber(value: $0) }
                grid.lineCap = Self.cap(line.cap)
                grid.path = gridPath
                layer.insertSublayer(grid, at: 0)
            }
            let marks = scene.markLayers(tile: index, in: layer)
            let group = layer.sublayers?.first { $0 is MarksLayer.Group }
            marks.forEach(follow)
            group.map(follow)
            return Tile(layer: layer, marks: marks, group: group)
        }

        /// A layer's marks in a tile, styled as it's drawn.
        private func shape(of number: Int, in index: Int) -> CAShapeLayer {
            let marks = scene.marksLayer(number, tile: index)
            follow(marks)
            return marks
        }

        /// Marks that come while the scale moves move with the rest.
        private func follow(_ marks: CALayer) {
            if let scaling, scaling.beginTime + scaling.duration > CACurrentMediaTime() {
                marks.add(scaling, forKey: "scale")
            }
        }

        // MARK: The y scale

        /// The scale for what's shown, as Health works it out (HKAbstractMinimumRangeScalingRule, then the
        /// axis's labels): the shown values' lowest and highest, widened evenly to the least span, each end
        /// rounded out to a label. Bars stand on 0.
        /// The scale set at once for what's shown, if anything is: until then the marks aren't drawn, so
        /// none stand on a scale that isn't theirs.
        private func setScale() {
            // A domain set, marks across the plot's height without values on it are drawn at once.
            guard shownExtent != nil || yDomain != nil && plots.allSatisfy(\.look.yInPlot) else { return }
            scale = padded(windowed(targetScale()))
            layoutScale(from: scale)
            scaled = true
        }

        /// The lowest and highest of what's shown, of all the layers: bars and areas with what they
        /// stand on, levels wherever they are. Nil while nothing is.
        private var shownExtent: (low: Double, high: Double)? { scene.shownExtent }

        /// `scale` widened by `yPadding`'s points at each end; `core` the scale before.
        private func padded(_ scale: (low: Double, high: Double)) -> (low: Double, high: Double) {
            core = scale
            return scene.padded(scale)
        }

        private func targetScale() -> (low: Double, high: Double) { scene.targetScale }

        /// The card's `chartYScale(domain:)` as it changes it: the scale moves to it as it follows a scroll
        /// (`followScale`) where the change is animated (`withAnimation`, `.animation(_:value:)`), else at once, as
        /// Swift Charts' does; one that comes while the chart scrolls once it has come to rest. A card that sets it
        /// from what it's shown has Health's scale with Swift Charts' own modifiers.
        package func setYDomain(_ domain: ClosedRange<Double>?, animated: Bool) {
            guard domain != yDomain else { return }
            yDomain = domain
            // Nothing drawn yet: set with the first marks. Scrolling: set as it comes to rest (`rest`).
            guard scaled, !moving else { return }
            if animated {
                // Just come to rest: with the scale's own move a moment after a scroll (`scheduleScale`), as Health's.
                if settle?.isValid == true { return }
                return followScale()
            }
            let before = scale
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            scale = padded(windowed(targetScale()))
            layoutScale(from: before)
            for (index, tile) in tiles { repath(tile, index) }
            CATransaction.commit()
            tellGeometry()
        }

        /// The card's x axes as it changes them: the plot laid out and drawn again with them.
        func setXAxes(_ axes: [EngineAxis]) {
            xAxes = axes
            laidOut = .zero
            setNeedsLayout()
        }

        /// The card's y axes as it changes them: their lines and values the ones the scale next moves to, at once
        /// with `rescale` (a domain that stays, or none of the card's).
        func setYAxes(_ axes: [EngineAxis], rescale: Bool) {
            yAxes = axes
            guard rescale, scaled else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layoutScale(from: scale)
            CATransaction.commit()
        }

        /// The scale moves once scrolling has stopped and stayed stopped a moment (Health waits 0.2 s:
        /// HKInteractiveChartViewController's delayed autoscale), only when it changes, over 0.3 s easing
        /// out (HKGraphView's autoscale animation, control points 0.333, 0, 0, 1), the tiles' shapes and
        /// the lines and values on the right together.
        private var settle: Timer?

        private func scheduleScale() {
            settle?.invalidate()
            settle = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.followScale() }
            }
        }

        private func followScale() {
            guard !scroller.isDragging, !scroller.isDecelerating else { return }
            // None yet: set at once when there's something shown to set it by.
            guard scaled else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                setScale()
                for (index, tile) in tiles { repath(tile, index) }
                CATransaction.commit()
                tellGeometry()
                return
            }
            let took = Lab.started()
            defer { Lab.note("scale", since: took) }
            let target = padded(windowed(targetScale()))
            guard target != scale else { return }
            let before = scale
            scale = target
            tellGeometry()
            // The marks are drawn on the new scale at once and stretched from where they stood on the old
            // back to it: a path's shape morphing into one with other bars in it would twist. A scale
            // still moving goes on from where it shows.
            let height = plotSize.height
            let stretch = (scale.high - scale.low) / (before.high - before.low)
            var from = CATransform3DScale(
                CATransform3DMakeTranslation(
                    0, (1 - stretch) * height / 2 - (scale.low - before.low) * height / (before.high - before.low), 0
                ), 1, stretch, 1
            )
            let first = tiles.values.first
            if let showing = (first?.group ?? first?.marks.first)?.presentation()?.transform {
                from = CATransform3DConcat(from, showing)
            }
            let animation = CABasicAnimation(keyPath: "transform")
            animation.fromValue = from
            animation.toValue = CATransform3DIdentity
            animation.duration = 0.3
            animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.333, 0, 0, 1)
            animation.beginTime = CACurrentMediaTime()
            scaling = animation
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (index, tile) in tiles {
                repath(tile, index)
                tile.marks.forEach { $0.add(animation, forKey: "scale") }
                tile.group?.add(animation, forKey: "scale")
            }
            CATransaction.commit()
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.3)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.333, 0, 0, 1))
            layoutScale(from: before)
            CATransaction.commit()
        }

        /// The scale moving, for tiles that come meanwhile to move with the rest.
        private var scaling: CABasicAnimation?

        /// The scale's lines and values for the scale now, moving from where they stood on `before`
        /// inside the transaction around it: a value on both moves with the marks, a new one comes in from
        /// where it would have been and fades in, one no longer on the scale goes to where it would be and
        /// fades out, as Health's axis moves with its autoscale.
        private func layoutScale(from before: (low: Double, high: Double)) {
            let scene = scene
            let duration = CATransaction.animationDuration()
            let animated = !CATransaction.disableActions() && duration > 0 && before != scale
            // Each value on the y axes, with every axis's marks there.
            let marks = scene.yTicks()
            let shown = Set(marks.map(\.value))
            let crowded = Set(marks.filter(\.crowded).map(\.value))
            // Each value's label as its axis writes it, for where it stands.
            var written: [Double: EngineAxis.Label] = [:]
            for tick in marks { if let label = tick.label { written[tick.value] = label } }
            func placeLabel(_ label: UILabel, of value: Double, at y: Double, opacity: CGFloat, in scene: PlotScene) {
                let place = scene.labelPlace(label.bounds.size, at: y, label: written[value])
                label.center = place.center
                label.alpha = place.out ? 0 : opacity
            }
            for tick in marks where ticks[tick.value] == nil {
                let value = tick.value
                let line = CAShapeLayer()
                line.anchorPoint = .zero
                // Its lines across the whole plot, its padding too.
                line.bounds = CGRect(x: 0, y: 0, width: scene.plotWidth, height: 1)
                let (path, stroke) = scene.line(of: tick)
                if let stroke { Self.stroke(line, stroke) }
                line.path = path
                line.strokeColor = line.strokeColor.flatMap {
                    UIColor(cgColor: $0).resolvedColor(with: traitCollection).cgColor
                }
                let label = UILabel()
                if let written = tick.label {
                    label.font = written.font
                    label.textColor = written.color
                    label.text = written.text
                }
                label.sizeToFit()
                // Where it would have stood, unseen, before it moves in.
                let from = scene.y(value, on: animated ? before : scale)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                line.position = CGPoint(x: plotX, y: from)
                line.opacity = animated ? 0 : 1
                layer.insertSublayer(line, at: 0)
                CATransaction.commit()
                UIView.performWithoutAnimation {
                    placeLabel(
                        label, of: value, at: from, opacity: animated || crowded.contains(value) ? 0 : 1, in: scene
                    )
                }
                // Under the marks: one standing over the axis's values covers them, as in Swift Charts.
                if yLabels.superview == nil { insertSubview(yLabels, belowSubview: plotView) }
                yLabels.addSubview(label)
                ticks[value] = (line, label)
            }
            // The lines move inside the transaction around this, with its duration and curve; the
            // values on the right move with them, on the same curve.
            // From where they show, a scale still moving going on from there.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (value, tick) in ticks {
                let showing = tick.line.presentation()
                let (position, opacity) = (
                    showing?.position ?? tick.line.position, showing?.opacity ?? tick.line.opacity
                )
                tick.line.position = CGPoint(x: plotX, y: scene.y(value, on: scale))
                tick.line.opacity = shown.contains(value) ? 1 : 0
                guard animated else { continue }
                for (key, from, to) in [
                    ("position", NSValue(cgPoint: position), NSValue(cgPoint: tick.line.position)),
                    ("opacity", NSNumber(value: opacity), NSNumber(value: tick.line.opacity)),
                ] as [(String, Any, Any)] {
                    let animation = CABasicAnimation(keyPath: key)
                    animation.fromValue = from
                    animation.toValue = to
                    animation.duration = duration
                    animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.333, 0, 0, 1)
                    tick.line.add(animation, forKey: key)
                }
            }
            CATransaction.commit()
            // Room for the widest value: the plot narrows to it, laid out again.
            let widest = shown.compactMap { ticks[$0]?.label.bounds.width }.max() ?? 0
            // Swift Charts' labels stand 4 points off the plot.
            if scene.besideAxis != nil, widest + 4 > scaleWidth {
                keeping = shownRange.0
                scaleWidth = (widest + 4).rounded(.up)
                laidOut = .zero
                setNeedsLayout()
            }
            let leaving = Set(ticks.keys).subtracting(shown)
            currentTicks = shown
            let move = {
                let now = self.scene
                for (value, tick) in self.ticks {
                    let opacity: CGFloat = shown.contains(value) && !crowded.contains(value) ? 1 : 0
                    placeLabel(tick.label, of: value, at: scene.y(value, on: self.scale), opacity: opacity, in: now)
                }
            }
            let finish = {
                for value in leaving where !self.currentTicks.contains(value) {
                    self.ticks[value]?.line.removeFromSuperlayer()
                    self.ticks[value]?.label.removeFromSuperview()
                    self.ticks[value] = nil
                }
            }
            guard animated else {
                move()
                finish()
                return
            }
            let curve = UIViewPropertyAnimator(
                duration: duration,
                controlPoint1: CGPoint(x: 0.333, y: 0),
                controlPoint2: CGPoint(x: 0, y: 1),
                animations: move
            )
            curve.addCompletion { _ in finish() }
            curve.startAnimation()
        }

        /// The values on the scale now; one that's left it goes once it has faded.
        private var currentTicks: Set<Double> = []

        /// A line drawn as an axis mark says.
        private static func stroke(_ layer: CAShapeLayer, _ line: EngineAxis.Line) {
            layer.strokeColor = line.color.cgColor
            layer.lineWidth = line.width
            layer.lineDashPattern = line.dash.isEmpty ? nil : line.dash.map { NSNumber(value: $0) }
            layer.lineCap = cap(line.cap)
        }

        private static func cap(_ cap: CGLineCap) -> CAShapeLayerLineCap {
            cap == .round ? .round : cap == .square ? .square : .butt
        }

        /// An axis's words in a text layer, where they stand.
        private static func text(_ words: PlotScene.Words, traits: UITraitCollection) -> CATextLayer {
            let label = words.label
            let text = CATextLayer()
            text.string = label.text
            text.font = label.font
            text.fontSize = label.font.pointSize
            text.foregroundColor = label.color.resolvedColor(with: traits).cgColor
            text.contentsScale = traits.displayScale
            text.frame = words.frame
            if let turned = words.turned {
                text.transform = CATransform3DMakeRotation(turned.angle, 0, 0, 1)
                text.position = turned.position
            }
            if words.cut {
                text.truncationMode = .end
                text.masksToBounds = true
            }
            return text
        }

        // MARK: Where marks are

        typealias Geometry = PlotGeometry

        /// Told where marks stand each time that changes: as it scrolls, lays out, rescales.
        var onGeometry: ((Geometry) -> Void)?

        private func tellGeometry() {
            guard let onGeometry, scaled else { return }
            onGeometry(scene.geometry(offset: scroller.contentOffset.x))
        }

        // MARK: Selecting

        /// Told the x under a finger held on the chart and moved, and nil when it lifts, as Swift Charts'
        /// `chartXSelection(value:)` tells its binding (docs/chart-engine.md §4.2): what's shown for it,
        /// a rule, a value, is the card's to draw. Told at most once a frame, and as the finger moves on to
        /// another of the first layer's points, with a tick, as Health's does; none, nothing is selected.
        var onSelect: ((Double?) -> Void)?
        /// Whether it ticks as the finger moves on to another point: not where the card plays its own haptic.
        var selectionTicks = true
        private let haptics = UISelectionFeedbackGenerator()
        private var selected: Int?

        @objc private func held(_ hold: UILongPressGestureRecognizer) {
            guard onSelect != nil || onSelectY != nil else { return }
            switch hold.state {
            case .began:
                scroller.isScrollEnabled = false
                haptics.prepare()
                let link = CADisplayLink(target: self, selector: #selector(selectFrame))
                link.add(to: .main, forMode: .common)
                selectLink = link
                // Along what the marks are drawn on, as far along as it is: the scroll view where the chart scrolls, else
                // the plain view in its place (one not on the screen tells nothing of where a finger is).
                selectAt = hold.location(in: plotView)
                selectFrame()
            case .changed:
                // Only where the finger is now: told once a frame, however fast its moves come.
                selectAt = hold.location(in: plotView)
            default:
                selectLink?.invalidate()
                selectLink = nil
                selectAt = nil
                scroller.isScrollEnabled = true
                selected = nil
                told = nil
                onSelect?(nil)
                onSelectY?(nil)
            }
        }

        private var selectLink: CADisplayLink?
        private var selectAt: CGPoint?
        /// Where the finger was last told at.
        private var told: CGPoint?

        /// `chartYSelection(value:)`: told the y under the finger as `onSelect` the x.
        var onSelectY: ((Double?) -> Void)?

        private let hold = UILongPressGestureRecognizer()
        private lazy var span: UILongPressGestureRecognizer = {
            let span = UILongPressGestureRecognizer(target: self, action: #selector(spanned(_:)))
            span.numberOfTouchesRequired = 2
            span.minimumPressDuration = 0.05
            span.allowableMovement = .greatestFiniteMagnitude
            span.delegate = self
            return span
        }()

        /// `chartXSelection(range:)`: told the span of x two fingers hold, low to high, as they move, and nil once
        /// they lift, as Swift Charts' range selection; one finger's selection gives way while they hold.
        var onSelectRange: (((Double, Double)?) -> Void)? {
            didSet { spans() }
        }

        /// `chartYSelection(range:)`: told the span of y the same two fingers hold, low to high.
        var onSelectYRange: (((Double, Double)?) -> Void)? {
            didSet { spans() }
        }

        /// Two fingers hold a span where a range along either axis is asked for.
        private func spans() {
            let asked = onSelectRange != nil || onSelectYRange != nil
            if asked, span.view == nil { addGestureRecognizer(span) }
            if !asked, span.view != nil { removeGestureRecognizer(span) }
        }

        package func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            (gestureRecognizer === hold && other === span) || (gestureRecognizer === span && other === hold)
        }

        /// The value x reads at a point across the scroller: back from the warp, or half a slot back where x is
        /// fitted to its bars.
        private func value(at point: CGFloat) -> Double {
            let x = start + point / pitch
            return xWarp?.invert(x) ?? x - shift
        }

        @objc private func spanned(_ span: UILongPressGestureRecognizer) {
            switch span.state {
            case .began, .changed:
                guard span.numberOfTouches >= 2 else { return }
                if span.state == .began {
                    scroller.isScrollEnabled = false
                    // One finger's selection ends as the second comes.
                    hold.isEnabled = false
                    hold.isEnabled = true
                }
                let (one, other) = (span.location(ofTouch: 0, in: plotView), span.location(ofTouch: 1, in: plotView))
                let (a, b) = (value(at: one.x), value(at: other.x))
                onSelectRange?((min(a, b), max(a, b)))
                let (c, d) = (yValue(at: one.y), yValue(at: other.y))
                onSelectYRange?((min(c, d), max(c, d)))
            default:
                scroller.isScrollEnabled = true
                onSelectRange?(nil)
                onSelectYRange?(nil)
            }
        }

        /// Told where the finger is each frame it moves, as Swift Charts tells its selection (iOS 27, measured: the
        /// value under the finger, not the nearest mark's); a tick as it comes to another of the first layer's points.
        @objc private func selectFrame() {
            guard let at = selectAt, at != told else { return }
            selectAt = nil
            told = at
            let took = Lab.started()
            let x = start + at.x / pitch
            if let index = nearest(to: x), index != selected {
                if selectionTicks { haptics.selectionChanged() }
                selected = index
            }
            onSelect?(value(at: at.x))
            onSelectY?(yValue(at: at.y))
            Lab.note("select", since: took)
        }

        /// The value y reads at a point down the scroller: on the scale, back from its warp.
        private func yValue(at point: CGFloat) -> Double {
            let height = plotSize.height
            let warped = scale.low + (height - (point - plotTop)) / height * (scale.high - scale.low)
            return yWarp?.invert(warped) ?? warped
        }

        /// How far into its slot the first layer's marks stand: a bar's or a period's rule's middle.
        private var middle: Double {
            switch mark {
            case .bars(let slot): slot / 2
            case .spans(let offset): offset
            default: 0
            }
        }

        private func nearest(to x: Double) -> Int? {
            guard series.count > 0 else { return nil }
            let slot = middle * 2
            let after = min(series.lowerBound(x - slot / 2), series.count - 1)
            let before = max(after - 1, 0)
            return abs(series.x[before] + slot / 2 - x) < abs(series.x[after] + slot / 2 - x) ? before : after
        }

        // MARK: Loading blocks

        private var blocks: [Int: SeriesColumns] = [:]
        /// The blocks in `series` now: those put together last.
        private var merged: Set<Int> = []
        private var loading: Set<Int> = []
        /// When each block was last wanted, for letting the least recent go past `most` points.
        private var wanted: [Int: Int] = [:]
        private var wants = 0
        /// Points kept loaded at most, the blocks wanted longest ago let go past it (§5: 200,000 a chart).
        var most = 200_000
        /// Whether the y scale has been set from loaded values yet: until then there's none to show.
        private var scaled = false
        /// Blocks come while the last ones are still being thinned: the latest are thinned after.
        private var merging = false
        private var thinNext:
            (
                blocks: Set<Int>, extent: (Double, Double)?, styles: [Layer]?, points: Int,
                make: @Sendable () -> [Columns]
            )?

        /// Asks for the blocks what's shown reaches into, then those a screen either side, as Health's
        /// chart loads ahead of the finger.
        private func fetch() {
            guard let source, thinned else { return }
            let (from, to) = shownRange
            let shown = source.plan.blocks(from: from, to: to)
            let around = source.plan.blocks(from: max(from - visible, start), to: min(to + visible, end))
            wants += 1
            for index in Array(shown) + around.filter({ !shown.contains($0) }) {
                guard source.plan.range(index).end > start else { continue }
                wanted[index] = wants
                guard blocks[index] == nil, !loading.contains(index) else { continue }
                loading.insert(index)
                let (blockStart, blockEnd) = source.plan.range(index)
                Lab.counts["load", default: 0] += 1
                switch source.load {
                case .points(let load):
                    Task {
                        let columns = (try? await load(max(blockStart, start), blockEnd)) ?? SeriesColumns(x: [], y: [])
                        loading.remove(index)
                        blocks[index] = columns
                        letGo()
                        merge()
                    }
                case .asked(let ask):
                    ask(index, max(blockStart, start), blockEnd)
                }
            }
        }

        /// Lets the blocks wanted longest ago go while more than `most` points are loaded.
        private func letGo() {
            var count = blocks.values.reduce(0) { $0 + $1.count }
            for index in blocks.keys.sorted(by: { wanted[$0, default: 0] < wanted[$1, default: 0] }) {
                guard count > most, wanted[index, default: 0] < wants else { break }
                count -= blocks[index]?.count ?? 0
                blocks[index] = nil
            }
        }

        /// The points of the asked-for blocks given (those of every block given so far, in order of x),
        /// with the blocks they now hold, as the first layer's.
        /// Blocks not among them are no longer had, and are asked for again when wanted.
        func provide(_ series: SeriesColumns, blocks given: Set<Int>) {
            loading.subtract(given)
            blocks = Dictionary(uniqueKeysWithValues: given.map { ($0, SeriesColumns(x: [], y: [])) })
            let rest = Self.sendable(Array(layers.dropFirst()))
            let mark = mark
            let look = Self.loadedLook(layers.first)
            thin(given, points: series.count + Self.points(rest)) { [(mark, series, nil, look)] + rest }
        }

        /// Draws `layers` from now on, x reaching from `first` to `last`, as a card's chart does when
        /// what its state holds changes: what's shown stays where it is as x reaches further. Layers that
        /// look as they did are drawn again where they are; others draw the tiles anew (a card's chart
        /// knows what its marks look like only once its first points have come).
        func replace(_ layers: [Layer], from first: Double, to last: Double) {
            let columns = Self.sendable(layers)
            thin([], reaching: (first, last), styles: layers, points: Self.points(columns)) { columns }
        }

        /// Whether two sets of layers are drawn alike: the same marks in the same colors, one over the other.
        private static func alike(_ one: [Layer], _ other: [Layer]) -> Bool {
            one.count == other.count
                && zip(one, other).allSatisfy {
                    $0.mark == $1.mark && $0.color == $1.color && $0.look == $1.look
                }
        }

        /// How the loaded series is drawn: as the first layer is, its bars standing.
        private static func loadedLook(_ layer: Layer?) -> PlotLayer.Look {
            var look = layer?.look ?? PlotLayer.Look()
            look.shape = .standing
            return look
        }

        /// Shows from `from` on, as a card's scroll position set asks.
        func scroll(to from: Double) {
            guard laidOut != .zero else {
                opening = from
                return
            }
            let last = max(scroller.contentSize.width - plotSize.width, 0)
            scroller.setContentOffset(CGPoint(x: min(max((from + shift - start) * pitch, 0), last), y: 0), animated: false)
        }

        /// x reaches from `extent`'s first to its last; what's shown stays.
        private func reach(_ extent: (Double, Double)) {
            // Centered, from the first bar's middle to the last's.
            var extent = extent
            if centersBars, !fitsEnds, let layer = layers.first(where: { if case .bars = $0.mark { true } else { false } }),
                case .bars(let slot) = layer.mark, extent.1 - extent.0 > slot
            {
                extent = (extent.0 + slot / 2, extent.1 - slot / 2)
            }
            // Not scrolling, fitted to its bars: laid out again for what it now holds.
            if fitsEnds {
                (start, end, reached) = (extent.0, extent.1, true)
                laidOut = .zero
                setNeedsLayout()
                return
            }
            // Once it reaches somewhere x only widens, so what's loaded changing as it scrolls never moves
            // the ground under the finger: a wider end only lengthens the scroll; only a start further back
            // moves what's shown along, and that's rare (a card's chartXScale domain fixes it).
            // A start further back goes back by whole tiles: the tiles drawn move along with what's shown,
            // as they are, and the scroll goes on under the finger.
            let back = reached && extent.0 < start ? ((start - extent.0) / visible).rounded(.up) : 0
            let wanted = reached ? (start - back * visible, max(extent.1, end)) : extent
            // An end a card puts at now moves on each time it's evaluated: by less than a point it isn't
            // worth a new content size, which would catch the bounce at the edge.
            guard back > 0 || !reached || (wanted.1 - end) * pitch >= 1 else { return }
            // Nothing reached yet: where it opens, else its start, as Swift Charts'.
            let from = opening.map { $0 + shift } ?? wanted.0
            let first = !reached
            (start, end) = wanted
            reached = true
            guard laidOut != .zero else { return }
            let moved = back * plotSize.width
            placing = true
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            scroller.contentSize = CGSize(width: max((end - start) * pitch, plotSize.width), height: bounds.height)
            content.frame = CGRect(origin: .zero, size: scroller.contentSize)
            if first {
                let last = max(scroller.contentSize.width - plotSize.width, 0)
                scroller.contentOffset.x = min(max((from - start) * pitch, 0), last)
                tiles.values.forEach { $0.layer.removeFromSuperlayer() }
                tiles = [:]
            } else if back > 0 {
                scroller.contentOffset.x += moved
                tiles = Dictionary(uniqueKeysWithValues: tiles.map { index, tile in
                    tile.layer.position.x += moved
                    return (index + Int(back), tile)
                })
            }
            CATransaction.commit()
            placing = false
            if first {
                shown = nil
                tellShown()
            }
            updateTiles()
        }

        /// Puts the loaded blocks together, oldest first.
        private func merge() {
            let parts = blocks.sorted { $0.key > $1.key }.map(\.value)
            let rest = Self.sendable(Array(layers.dropFirst()))
            let mark = mark
            let look = Self.loadedLook(layers.first)
            thin(Set(blocks.keys), points: parts.reduce(0) { $0 + $1.count } + Self.points(rest)) {
                [(mark, SeriesColumns(x: parts.flatMap(\.x), y: parts.flatMap(\.y)), nil, look)] + rest
            }
        }

        /// Up to how many points are thinned where they come, to be drawn in the frame they come in rather than after a
        /// hop to another thread and back: 10,000 take 1.6 ms (iOS 27 simulator; 100 0.04 ms, 1,000 0.19 ms, 100,000
        /// 15 ms, more than a frame).
        static let thinsAtOnce = 10_000

        /// How many points layers hold, their tops and bases.
        nonisolated private static func points(_ layers: [Columns]) -> Int {
            layers.reduce(0) { $0 + $1.top.count + ($1.base?.count ?? 0) }
        }

        /// Thins the points, `points` of them, at once where they're few, else off the main thread; then redraws what's
        /// shown with them and moves the scale to them.
        /// `styles`, when given, are the layers as they're to look from now on (their points are `make`'s).
        private func thin(
            _ indices: Set<Int>,
            reaching extent: (Double, Double)? = nil,
            styles: [Layer]? = nil,
            points: Int,
            _ make: @escaping @Sendable () -> [Columns]
        ) {
            guard !merging else {
                thinNext = (indices, extent, styles, points, make)
                return
            }
            if points <= Self.thinsAtOnce {
                let columns = make()
                took(columns, Self.plots(columns), indices, reaching: extent, styles: styles)
                return
            }
            merging = true
            Task {
                let (columns, plots) = await Task.detached(priority: .userInitiated) {
                    let columns = make()
                    return (columns, Self.plots(columns))
                }.value
                merging = false
                took(columns, plots, indices, reaching: extent, styles: styles)
                if let next = thinNext {
                    thinNext = nil
                    thin(next.blocks, reaching: next.extent, styles: next.styles, points: next.points, next.make)
                }
            }
        }

        /// The points thinned, drawn: what's shown redrawn with them, the scale moved to them.
        private func took(
            _ columns: [Columns],
            _ plots: [PlotLayer],
            _ indices: Set<Int>,
            reaching extent: (Double, Double)?,
            styles: [Layer]?
        ) {
            var next = styles ?? layers
            for (index, drawn) in columns.enumerated() where index < next.count {
                (next[index].top, next[index].base) = (drawn.top, drawn.base)
            }
            let restyled = !Self.alike(next, layers)
            // Layers the same as before but for some come or gone at the top (a selection's rule): only
            // those added to the tiles or taken off them, the rest as they are.
            let kept = zip(next, layers).prefix { $0.mark == $1.mark && $0.color == $1.color }.count
            // Not where marks blend: they're one picture.
            let ontop =
                restyled && kept == min(next.count, layers.count) && kept > 0
                && !(next + layers).contains { $0.look.blend != nil }
            layers = next
            self.plots = plots
            thinned = true
            merged = indices
            if let extent { reach(extent) }
            // Not laid out yet (a chart just made, or one fitted to its ends again): the layout sets the scale and
            // draws the tiles, once, at the chart's size.
            guard laidOut != .zero else { return setNeedsLayout() }
            if ontop {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                for (index, tile) in tiles {
                    for marks in tile.marks.dropFirst(kept) { marks.removeFromSuperlayer() }
                    let added = (kept..<next.count).map { number in
                        let marks = shape(of: number, in: index)
                        tile.layer.addSublayer(marks)
                        return marks
                    }
                    tiles[index]?.marks = Array(tile.marks.prefix(kept)) + added
                }
                CATransaction.commit()
            } else if restyled {
                for tile in tiles.values { tile.layer.removeFromSuperlayer() }
                tiles = [:]
                updateTiles()
            }
            redraw()
        }

        /// The tiles drawn again with what's loaded: on the scale where one is set, which then follows
        /// them as it does after a scroll; set at once where none is yet.
        private func redraw() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if !scaled { setScale() }
            for (index, tile) in tiles { repath(tile, index) }
            CATransaction.commit()
            tellGeometry()
            shown = nil
            tellShown()
            scheduleScale()
        }

        // MARK: Scrolling

        package func scrollViewDidScroll(_ scrollView: UIScrollView) {
            // Its size being set moves it on the way to where it's put: not a scroll.
            guard !placing else { return }
            followScroller()
            updateTiles()
            tellShown()
            fetch()
            tellGeometry()
        }

        /// What's shown, kept and told when it has moved on by a slot.
        /// Set while the scroll view's size and offset are set together.
        private var placing = false

        private func tellShown() {
            // Nothing's shown till x reaches somewhere and the chart's laid out.
            guard reached, laidOut != .zero else { return }
            // From the slot edge nearest the shown stretch's start, so a summary covers whole days.
            let (from, _) = shownRange
            let date = Date(timeIntervalSince1970: from - shift)
            // Swift Charts tells the value at the plot's start as it is.
            let slot = date
            let latest = scroller.contentOffset.x >= scroller.contentSize.width - scroller.bounds.width - 0.5
            guard shown.map({ $0 != (slot, latest) }) ?? true else { return }  // nil again as blocks come
            shown = (slot, latest)
            guard let onShown else { return }
            let (first, last) = (slot.timeIntervalSince1970, slot.timeIntervalSince1970 + visible)
            let points = series.lowerBound(first)..<series.lowerBound(last)
            let complete =
                source.map { source in
                    source.plan.blocks(from: first, to: last).allSatisfy {
                        merged.contains($0) || source.plan.range($0).end <= start
                    }
                } ?? true
            onShown(
                Shown(
                    from: first, to: last, latest: latest, complete: complete, x: series.x[points], y: series.y[points]
                )
            )
        }

        package func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            settle?.invalidate()
            dragFrom = shownRange.0 - shift
            Lab.mark("drag")
        }

        package func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate { rest() }
        }

        package func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { rest() }

        package func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { rest() }

        /// Come to rest: where it shows is told again, now it isn't moving, and the scale follows it.
        private func rest() {
            scheduleScale()
            // After the scroll view has let go of the drag, so it no longer counts as moving.
            DispatchQueue.main.async { [weak self] in
                guard let self, !moving else { return }
                shown = nil
                tellShown()
            }
        }

        /// Where a swipe settles, as the card aligns it (`ChartScrollTarget.settle`); else where it coasts to.
        package func scrollViewWillEndDragging(
            _ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>
        ) {
            let last = max(scrollView.contentSize.width - scrollView.bounds.width, 0)
            if let scrollTarget {
                let value = scrollTarget.settle(
                    start + targetContentOffset.pointee.x / pitch - shift,
                    from: dragFrom,
                    page: visible,
                    velocity: velocity.x,
                    calendar: calendar
                )
                targetContentOffset.pointee.x = min(max((value + shift - start) * pitch, 0), last)
            }
        }
    }

    // MARK: What VoiceOver says

    extension EngineChartView {
        typealias Speech = ChartSpeech

        /// The marks VoiceOver goes through, and how x reads: names, dates or numbers.
        struct Spoken: Equatable {
            var items: [Item] = []
            var categories: [String] = []
            var dates = false
            /// What the marks reach along x as they're read: dates are gathered over it rounded out to their bars' unit.
            var reach: [Double]?
            var unit: Calendar.Component?

            struct Item: Equatable {
                var x: Double
                var y: Double
                var series: String?
                var noun: String
                var stacked: Bool
                /// A `RuleMark(y:)`: a line across the plot at y.
                var level: Bool
                var order: Int
                var speech: Speech?
                /// A point's, read for its spread, not how it goes.
                var scattered = false
                /// `symbolSize(by:)` a number: read after its value.
                var size: Double?
                /// A range's low end (`yStart:yEnd:`), read with its top after its stretch's name.
                var base: Double?
                /// A bar, and whether it's left unstacked: bars at a name are read by their total, unless unstacked.
                var bar = false
                var unstacked = false
                /// A mark read on its own, not gathered in a stretch, and its place among the marks as written.
                var form: Form?
                var written = 0
            }

            /// A mark Swift Charts reads on its own (iOS 27, measured): what it's called and its value, each read
            /// from its pieces, and where VoiceOver finds it each way.
            struct Form: Equatable {
                var label: [Piece] = []
                var value: [Piece] = []
                var x = Extent.plot
                var y = Extent.plot
            }

            /// Text, or a value along x or up y read as the chart reads it.
            enum Piece: Equatable {
                case text(String)
                case x(Double)
                case y(Double)
            }

            /// Where a mark is one way: the plot's whole length; from and to; a line's width at a value, or at the
            /// plot's middle; so many points about a value.
            enum Extent: Equatable {
                case plot
                case values(Double, Double)
                case line(Double?)
                case points(Double, size: Double)
            }
        }

        /// One thing VoiceOver reads: where along x (a level, the line at y across the plot), what it's
        /// called and its value.
        struct SpokenGroup {
            var from: Double
            var to: Double
            var level: Double?
            var label: String
            var value: String
            /// Where it is each way, for a mark read on its own.
            var box: (x: Spoken.Extent, y: Spoken.Extent)?
        }

        /// The marks gathered as Swift Charts gathers them for VoiceOver (iOS 27, measured): at names, a
        /// name's marks, called by the name (and the series, alone there), a value, or stacked bars' total
        /// and how many series ("total 7, 2 Teams"); along numbers or dates, the marks in each stretch a
        /// tenth of x's long rounded to a round length ("3 to 3.5"; "30 to 20, 2 values"); a rule across at
        /// y its value. Values read to the y axis's step (2.5 on a scale of thousands reads "2").
        func spokenGroups() -> [SpokenGroup] {
            let items = spoken.items
            // Values to three figures of the scale's reach, a half to the even one (iOS 27, measured: on a scale to 3
            // 1.2345 reads "1.23", to 30 "12.3", to 8,000 2.5 reads "2").
            let most = max(abs(yWarp?.invert(core.low) ?? core.low), abs(yWarp?.invert(core.high) ?? core.high))
            let step = most > 0 ? pow(10, floor(log10(most)) - 2) : 1
            let y = { (value: Double) in Self.number(value, step: step) }
            var levels: [SpokenGroup] = []
            var levelsFirst = false
            if let firstLevel = items.first(where: \.level), let firstOther = items.first(where: { !$0.level }) {
                levelsFirst = firstLevel.order < firstOther.order
            } else {
                levelsFirst = true
            }
            for item in items where item.level {
                levels.append(SpokenGroup(from: start, to: end, level: item.y, label: item.speech?.label ?? "", value: item.speech?.value ?? y(item.y)))
            }
            // Bars in named rows each read by the row and where they run; rules from and to by where they run,
            // their value where they stand (iOS 27, measured: "Design 1 to 4"; "1 to 4", "0").
            let dates = spoken.dates
            let along = { (value: Double) in dates ? Self.date(value, step: 60) : Self.number(value, step: 0.01) }
            let read = { (pieces: [Spoken.Piece]) in
                pieces.map { piece in
                    switch piece {
                    case .text(let text): text
                    case .x(let value): along(value)
                    case .y(let value): y(value)
                    }
                }.joined()
            }
            // In the order they're written.
            let own = items.filter { $0.form != nil }.sorted { $0.written < $1.written }.compactMap { item -> SpokenGroup? in
                guard let form = item.form else { return nil }
                var group = SpokenGroup(
                    from: item.x, to: item.x, label: item.speech?.label ?? read(form.label), value: item.speech?.value ?? read(form.value)
                )
                group.box = (form.x, form.y)
                return group
            }
            let marks = items.filter { !$0.level && $0.form == nil }.sorted { ($0.x, $0.order) < ($1.x, $1.order) }
            var keyed: [(key: Int, from: Double, to: Double, label: String, items: [Spoken.Item])] = []
            let names = spoken.categories
            // Numbers over the axis's stretch; dates over the marks', bars' rounded out to their unit (iOS 27, measured:
            // 14 days' bars from 10:58 gather in twos, from midnight in ones; 15 hours' points in hours), from the day's
            // start.
            let reach = spoken.reach ?? [start, end]
            var (first, last) = (reach[0], reach[1])
            if let unit = spoken.unit {
                let from = calendar.dateInterval(of: unit, for: Date(timeIntervalSince1970: first))?.start.timeIntervalSince1970 ?? first
                let to = calendar.dateInterval(of: unit, for: Date(timeIntervalSince1970: last))
                (first, last) = (from, to.map { $0.start.timeIntervalSince1970 < last ? $0.end.timeIntervalSince1970 : last } ?? last)
                if last <= first { last = calendar.dateInterval(of: unit, for: Date(timeIntervalSince1970: first))?.end.timeIntervalSince1970 ?? first }
            }
            // On a warped x, over the values themselves (iOS 27, measured: log 1 to 10,000 in thousands).
            let span = xWarp.map { $0.invert(end) - $0.invert(start) } ?? (end - start)
            let bin = spoken.dates ? Self.roundTime((last - first) / 10) : Self.roundNumber(span / 10)
            let origin = spoken.dates ? calendar.startOfDay(for: Date(timeIntervalSince1970: first)).timeIntervalSince1970 : 0
            for item in marks {
                let key: Int
                let from: Double
                let label: String
                if !names.isEmpty {
                    key = Int(floor(item.x))
                    guard names.indices.contains(key) else { continue }
                    (from, label) = (Double(key), names[key])
                } else {
                    guard bin > 0 else { continue }
                    // Numbers by the bare quotient, as Swift Charts (2.8 in 0.2s is read in 2.6 to 2.8).
                    key = Int(floor((item.x - origin) / bin + (spoken.dates ? 1e-9 : 0)))
                    from = origin + Double(key) * bin
                    label = spoken.dates
                        ? Self.date(from, step: bin) + " to " + Self.date(from + bin, step: bin)
                        : Self.number(from, step: bin) + " to " + Self.number(from + bin, step: bin)
                }
                if keyed.last?.key == key {
                    keyed[keyed.count - 1].items.append(item)
                } else {
                    keyed.append((key, from, names.isEmpty ? from + bin : from + 1, label, [item]))
                }
            }
            let gathered = keyed.map { group -> SpokenGroup in
                let items = group.items
                // Ranges read where they run after the stretch's name; several, the stretch alone.
                if items.contains(where: { $0.base != nil }) {
                    let ranged = items.count == 1 ? items[0].base.map { group.label + " " + y($0) + " to " + y(items[0].y) } : nil
                    return SpokenGroup(from: group.from, to: group.to, label: items[0].speech?.label ?? ranged ?? group.label, value: items[0].speech?.value ?? "")
                }
                if items.count == 1, let item = items.first {
                    let named = item.series.map { group.label + " " + $0 } ?? group.label
                    let sized = item.size.map { ", " + Self.number($0, step: 0.01) } ?? ""
                    return SpokenGroup(
                        from: group.from, to: group.to, label: item.speech?.label ?? named, value: item.speech?.value ?? y(item.y) + sized
                    )
                }
                let series = Set(items.compactMap(\.series))
                let counted = series.count > 1 ? Self.counted(series.count, items[0].noun) : Self.counted(items.count, "value")
                // At a name, bars (unless unstacked) by their total, others by their average, the series counted
                // where there are several; along x, several series by their spread.
                let several = series.count > 1 ? ", " + counted : ""
                let value =
                    !names.isEmpty
                    ? items.allSatisfy({ $0.bar && !$0.unstacked })
                        ? "total " + y(items.map(\.y).reduce(0, +)) + several
                        : "average " + y(items.map(\.y).reduce(0, +) / Double(items.count)) + several
                    : Self.trend(items.map(\.y), scattered: series.count > 1 || items.allSatisfy(\.scattered), y) + ", " + counted
                return SpokenGroup(from: group.from, to: group.to, label: group.label, value: value)
            }
            return levelsFirst ? levels + own + gathered : own + gathered + levels
        }

        /// How a series' values in a stretch go, as Swift Charts reads them (iOS 27, measured): two values from the
        /// first to the last; the same the entire time; points by their spread; else rising or falling from the
        /// least to the most (consistently where never turning back), or varying between them, the one reached
        /// first first.
        static func trend(_ values: [Double], scattered: Bool, _ y: (Double) -> String) -> String {
            guard let low = values.min(), let high = values.max(), let first = values.first, let last = values.last else { return "" }
            if values.count == 2 { return y(first) + " to " + y(last) }
            if low == high { return y(first) + " the entire time" }
            let lowFirst = values.firstIndex(of: low)! < values.firstIndex(of: high)!
            let between = "varies between " + (lowFirst ? y(low) + " and " + y(high) : y(high) + " and " + y(low))
            if scattered { return between }
            let steps = zip(values, values.dropFirst())
            if first == low, last == high {
                return y(first) + " to " + y(last) + ", increases " + (steps.allSatisfy { $0 <= $1 } ? "consistently" : "inconsistently")
            }
            if first == high, last == low {
                return y(first) + " to " + y(last) + ", decreases " + (steps.allSatisfy { $0 >= $1 } ? "consistently" : "inconsistently")
            }
            return "starts at " + y(first) + ", " + between + ", ends at " + y(last)
        }

        /// A number to `step`'s decimals, thousands grouped, a half to the even one, as Swift Charts reads.
        static func number(_ value: Double, step: Double) -> String {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            formatter.roundingMode = .halfEven
            formatter.maximumFractionDigits = step >= 1 || step <= 0 ? 0 : Int(ceil(-log10(step) - 1e-9))
            return formatter.string(from: NSNumber(value: value)) ?? String(value)
        }

        /// A moment as Swift Charts reads a stretch's ends: to the minute, or to the hour for stretches of days.
        static func date(_ seconds: Double, step: Double) -> String {
            let date = Date(timeIntervalSince1970: seconds)
            return step >= 86_400
                ? date.formatted(.dateTime.year().month(.abbreviated).day().hour()) : date.formatted(date: .abbreviated, time: .shortened)
        }

        /// "2 Teams", "3 values", as the language says it of so many.
        static func counted(_ count: Int, _ noun: String) -> String {
            let said = AttributedString(localized: "^[\(count) \(noun.isEmpty ? "value" : noun)](inflect: true)")
            return String(said.characters)
        }

        /// The round length for `length`: 1, 2 or 5 of a power of ten, from 1.35, 2.85 and 6.5 of it on up
        /// (iOS 27, measured: a tenth of 13 is read in 1s, of 14 in 2s, 28 in 2s, 29 in 5s, 64 in 5s, 66 in 10s).
        static func roundNumber(_ length: Double) -> Double {
            guard length > 0 else { return 0 }
            let power = pow(10, floor(log10(length)))
            let mantissa = length / power
            return power * (mantissa < 1.35 ? 1 : mantissa < 2.85 ? 2 : mantissa < 6.5 ? 5 : 10)
        }

        /// The round stretch of time nearest `length`, in seconds.
        static func roundTime(_ length: Double) -> Double {
            guard length > 0 else { return 0 }
            // No 10 minutes or 2 hours (iOS 27, measured: 12 minutes in 15s, 2.4 hours in 3s); the longer of two
            // from a little under their middle (16.8 hours in days, 31.2 in days, 33.6 in twos).
            let lengths: [Double] = [
                1, 2, 5, 15, 30, 60, 120, 300, 900, 1_800, 3_600, 10_800, 21_600, 43_200, 86_400, 172_800,
                604_800, 2_629_800, 7_889_400, 15_778_800, 31_557_600,
            ]
            return zip(lengths, lengths.dropFirst()).first { length < 0.955 * ($0 * $1).squareRoot() }?.0 ?? lengths[lengths.count - 1]
        }

        /// VoiceOver's elements for the groups, each over its stretch of the plot, its whole height (a level
        /// a line at y across it), where it stands now.
        func speakingElements() -> [UIAccessibilityElement] {
            guard scaled else { return [] }
            return spokenGroups().map { group in
                let element = SpokenElement(accessibilityContainer: self)
                element.group = group
                element.accessibilityLabel = group.label
                element.accessibilityValue = group.value
                return element
            }
        }

        /// Where a group stands in the chart now, scrolled and scaled as it is.
        func frame(of group: SpokenGroup) -> CGRect {
            let geometry = Geometry(
                start: start, pitch: pitch, offset: scroller.contentOffset.x, low: scale.low, high: scale.high, plot: plotSize,
                left: plotX + xPadding.0,
                warp: yWarp, xWarp: xWarp, top: plotTop
            )
            if let level = group.level {
                return CGRect(x: plotX, y: geometry.point(x: start, y: level).y - 0.5, width: plotSize.width, height: 1)
            }
            // On its own: where it is each way.
            if let box = group.box {
                func span(_ extent: Spoken.Extent, _ place: (Double) -> Double, from start: Double, length: Double) -> (Double, Double) {
                    switch extent {
                    case .plot: return (start, length)
                    case .line(let at): return ((at.map(place) ?? start + length / 2) - 0.5, 1)
                    case .points(let at, let size): return (place(at) - size / 2, size)
                    case .values(let a, let b):
                        let (from, to) = (place(a), place(b))
                        return (min(from, to), abs(to - from))
                    }
                }
                let x = span(box.x, { geometry.point(x: $0, y: nil).x }, from: geometry.left, length: plotSize.width)
                let y = span(box.y, { geometry.point(x: start, y: $0).y }, from: plotTop, length: plotSize.height)
                return CGRect(x: x.0, y: y.0, width: x.1, height: y.1)
            }
            // Fitted to its bars, a value stands half a slot on, where its bar is drawn.
            let shift = self.shift
            let from = geometry.point(x: group.from + shift, y: nil).x
            let to = geometry.point(x: group.to + shift, y: nil).x
            // Warped, a stretch from where the scale doesn't reach (a log's 0) starts at the plot's start, as wide
            // as the plot at most, as Swift Charts' does.
            if xWarp != nil, from < geometry.left {
                return CGRect(x: geometry.left, y: plotTop, width: min(to - from, plotSize.width), height: plotSize.height)
            }
            return CGRect(x: from, y: plotTop, width: to - from, height: plotSize.height)
        }

        /// An element whose frame follows the chart as it scrolls, so VoiceOver keeps its place.
        final class SpokenElement: UIAccessibilityElement {
            var group: SpokenGroup?

            override var accessibilityFrame: CGRect {
                get {
                    guard let chart = accessibilityContainer as? EngineChartView, let group else { return .zero }
                    return UIAccessibility.convertToScreenCoordinates(chart.frame(of: group), in: chart)
                }
                set {}
            }
        }
    }

#endif
