#if canImport(SwiftUI)
    import ChartEngine
    import CoreText
    import SwiftUI
    #if canImport(UIKit)
        import UIKit
    #else
        import AppKit
    #endif
    #if !os(watchOS)
        import QuartzCore
    #endif

    /// What the engine draws, as SwiftUI draws it, for where its views can't be (a widget, a Live Activity, off iOS):
    /// shapes as paths, words as text, styles as SwiftUI's own, each where it stands, never a picture of them. What's
    /// handed on is a few paths and words (iOS 27: a Lock Screen's chart was 1.3 MB as a picture at 3x), drawn by the
    /// system as it draws the rest of the card, in any light, at any scale. What the chart wrote that a path's colors
    /// don't say is said in SwiftUI too: a style that isn't a color painted over each mark (or the plot), a shadow, a
    /// blur, a blend with what's under it, a mask.
    struct EngineDrawing {
        /// One thing drawn, where it stands in the drawing, as much seen as `opacity` says, cut to `clip` where it is,
        /// with SwiftUI's effects as the chart wrote them.
        struct Item {
            enum Kind {
                case shape(path: CGPath, fill: CGColor?, evenOdd: Bool, stroke: CGColor?, style: StrokeStyle)
                /// Marks in a style that isn't a color, as SwiftUI paints them: `path` in `frame`'s own points, the
                /// style laid over `frame` (a mark's, a line's whole run, or the plot's), filled or, with `stroke`,
                /// stroked.
                case styled(path: CGPath, frame: CGRect, style: AnyShapeStyle, stroke: StrokeStyle?)
                case text(String, font: CTFont, color: CGColor, size: CGSize, alignment: Alignment)
                case gradient(stops: [Gradient.Stop], start: UnitPoint, end: UnitPoint, size: CGSize)
                /// Things drawn together, as one: shown only where `mask`'s are, and shadowed or blended as a whole.
                case group([Item], mask: [Item]?)
            }
            var kind: Kind
            /// Where its middle stands, and how it's turned, for what isn't a path.
            var center = CGPoint.zero
            var angle = 0.0
            var opacity = 1.0
            var clip: CGRect?
            /// `shadow(color:radius:x:y:)`, `blur(radius:)` and `blendMode(_:)` as the chart wrote them, SwiftUI's own.
            var shadow: Shadow?
            var blur: Double?
            var blend: BlendMode?

            struct Shadow {
                var color: CGColor
                var radius: Double
                var x: Double
                var y: Double
            }
        }

        var size: CGSize
        var items: [Item] = []
    }

    extension EngineDrawing {
        /// A path's marks (its subpaths) in runs where none overlaps another, each run one path: marks apart fill as
        /// one as they would one by one; where one overlaps, a run of its own over the last, to build up as it does.
        private static func apart(_ path: CGPath) -> [CGPath] {
            var runs: [CGPath] = []
            var run = CGMutablePath()
            var boxes: [CGRect] = []
            var mark = CGMutablePath()
            func close() {
                guard !mark.isEmpty else { return }
                let box = mark.boundingBoxOfPath.insetBy(dx: 0.01, dy: 0.01)
                if boxes.contains(where: { $0.intersects(box) }) {
                    runs.append(run)
                    (run, boxes) = (CGMutablePath(), [])
                }
                run.addPath(mark)
                boxes.append(box)
                mark = CGMutablePath()
            }
            path.applyWithBlock { element in
                let points = element.pointee.points
                switch element.pointee.type {
                case .moveToPoint:
                    close()
                    mark.move(to: points[0])
                case .addLineToPoint: mark.addLine(to: points[0])
                case .addQuadCurveToPoint: mark.addQuadCurve(to: points[1], control: points[0])
                case .addCurveToPoint: mark.addCurve(to: points[2], control1: points[0], control2: points[1])
                case .closeSubpath: mark.closeSubpath()
                @unknown default: break
                }
            }
            close()
            if !run.isEmpty { runs.append(run) }
            return runs
        }

        /// A path's marks, each its own subpath.
        static func marks(_ path: CGPath) -> [CGPath] {
            var marks: [CGPath] = []
            var mark = CGMutablePath()
            path.applyWithBlock { element in
                let points = element.pointee.points
                switch element.pointee.type {
                case .moveToPoint:
                    if !mark.isEmpty { marks.append(mark) }
                    mark = CGMutablePath()
                    mark.move(to: points[0])
                case .addLineToPoint: mark.addLine(to: points[0])
                case .addQuadCurveToPoint: mark.addQuadCurve(to: points[1], control: points[0])
                case .addCurveToPoint: mark.addCurve(to: points[2], control1: points[0], control2: points[1])
                case .closeSubpath: mark.closeSubpath()
                @unknown default: break
                }
            }
            if !mark.isEmpty { marks.append(mark) }
            return marks
        }

        /// SwiftUI's blend mode for Core Graphics' (the chart's were SwiftUI's names, `ChartView.cgBlendMode`).
        static func blendMode(_ mode: CGBlendMode) -> BlendMode {
            switch mode {
            case .multiply: .multiply
            case .screen: .screen
            case .overlay: .overlay
            case .darken: .darken
            case .lighten: .lighten
            case .colorDodge: .colorDodge
            case .colorBurn: .colorBurn
            case .softLight: .softLight
            case .hardLight: .hardLight
            case .difference: .difference
            case .exclusion: .exclusion
            case .hue: .hue
            case .saturation: .saturation
            case .color: .color
            case .luminosity: .luminosity
            case .sourceAtop: .sourceAtop
            case .destinationOver: .destinationOver
            case .destinationOut: .destinationOut
            case .plusDarker: .plusDarker
            case .plusLighter: .plusLighter
            default: .normal
            }
        }

        /// `string` cut short at its end with an ellipsis to fit `width` in `font`, as a text layer draws it.
        static func fitted(_ string: String, font: CTFont, width: CGFloat) -> String {
            let attributed = NSAttributedString(string: string, attributes: [.font: font])
            let line = CTLineCreateWithAttributedString(attributed)
            guard CTLineGetTypographicBounds(line, nil, nil, nil) > width else { return string }
            let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: [.font: font]))
            guard let cut = CTLineCreateTruncatedLine(line, width, .end, token) else { return "" }
            // The words the cut line keeps, without the ellipsis it ends with.
            let runs = (CTLineGetGlyphRuns(cut) as? [CTRun]) ?? []
            let kept = runs.map { CTRunGetStringRange($0) }.filter { $0.location + $0.length <= string.utf16.count }
            guard let last = kept.map({ $0.location + $0.length }).max(), last > 0 else { return "" }
            let end = String.Index(utf16Offset: last, in: string)
            return String(string[..<end]) + "…"
        }
    }

    @MainActor extension EngineDrawing {
        /// A chart laid out without its view (`PlotScene.laidOut`), drawn as its view's layers would be: y's lines, y's
        /// values, then the tiles that show, each with x's lines, x's words and its marks, cut to the plot where the chart
        /// scrolls.
        init(_ scene: PlotScene) {
            self.init(size: scene.bounds)
            // Colors that aren't resolved for the traits read as they would where the view is.
            scene.traits.asCurrent { MainActor.assumeIsolated { draw(scene) } }
        }

        private mutating func draw(_ scene: PlotScene) {
            let traits = scene.traits
            let plot = scene.plotSize
            let ticks = scene.scaled ? scene.yTicks() : []
            for tick in ticks {
                let (path, stroke) = scene.line(of: tick)
                guard let stroke, !path.isEmpty else { continue }
                let place = CGAffineTransform(translationX: scene.plotX, y: scene.y(tick.value, on: scene.scale))
                line(path, place, stroke, traits: traits, clip: nil)
            }
            // Scrolling along y, its values are cut off at the plot's bottom.
            let values =
                scene.yWindow == nil
                ? nil : CGRect(x: 0, y: 0, width: scene.bounds.width, height: scene.plotTop + plot.height)
            for tick in ticks where !tick.crowded {
                guard let label = tick.label, !label.text.isEmpty else { continue }
                let size = PlotScene.labelSize(label)
                let place = scene.labelPlace(size, at: scene.y(tick.value, on: scene.scale), label: label)
                guard !place.out else { continue }
                let color = traits.resolve(label.color)
                let kind = Item.Kind.text(
                    label.text,
                    font: label.font as CTFont,
                    color: color,
                    size: size,
                    alignment: .leading
                )
                items.append(Item(kind: kind, center: place.center, clip: values))
            }
            // The tiles, in the scroller.
            let left = scene.plotX + scene.xPadding.0
            let cut =
                scene.fitsEnds || scene.unclipped
                ? nil : CGRect(x: left, y: 0, width: plot.width, height: scene.bounds.height)
            for index in scene.tiles(at: scene.offset) {
                let origin = CGPoint(x: left + Double(index) * plot.width - scene.offset, y: 0)
                let axis = scene.xMarks(tile: index)
                let tile = CGAffineTransform(translationX: origin.x, y: origin.y)
                for (stroke, path) in axis.strokes.reversed() { line(path, tile, stroke, traits: traits, clip: cut) }
                for words in axis.words { self.words(words, at: origin, traits: traits, clip: cut) }
                marks(scene, tile: index, at: origin, clip: cut)
            }
        }

        /// An axis's line, stroked as it says.
        private mutating func line(
            _ path: CGPath,
            _ place: CGAffineTransform,
            _ stroke: EngineAxis.Line,
            traits: ChartTraits,
            clip: CGRect?
        ) {
            var transform = place
            guard let placed = path.copy(using: &transform) else { return }
            let style = StrokeStyle(
                lineWidth: stroke.width,
                lineCap: stroke.cap,
                miterLimit: 10,
                dash: stroke.dash.map { CGFloat($0) }
            )
            let color = traits.resolve(stroke.color)
            items.append(
                Item(kind: .shape(path: placed, fill: nil, evenOdd: false, stroke: color, style: style), clip: clip)
            )
        }

        /// An axis's words, as a text layer draws them: from the top, cut short where they're cut.
        private mutating func words(
            _ words: PlotScene.Words,
            at origin: CGPoint,
            traits: ChartTraits,
            clip: CGRect?
        ) {
            let label = words.label
            guard !label.text.isEmpty else { return }
            let font = CTFontCreateCopyWithAttributes(label.font, label.font.pointSize, nil, nil)
            let text = words.cut ? Self.fitted(label.text, font: font, width: words.frame.width) : label.text
            let color = traits.resolve(label.color)
            let kind = Item.Kind.text(text, font: font, color: color, size: words.frame.size, alignment: .topLeading)
            var item = Item(
                kind: kind,
                center: CGPoint(x: origin.x + words.frame.midX, y: origin.y + words.frame.midY),
                clip: clip
            )
            if let turned = words.turned {
                item.center = CGPoint(x: origin.x + turned.position.x, y: origin.y + turned.position.y)
                item.angle = atan2(sin(turned.angle), cos(turned.angle)) * 180 / .pi
            }
            items.append(item)
        }

        /// A tile's marks, layer by layer (`layer`), where its view's layers would be: the layers a mask shows through
        /// (`mask { … }`) as one, shown only where the mask's marks are; where marks blend with what's under them
        /// (`blendMode(_:)`), all of them as one, composited apart from the card under the chart, as the view's are.
        private mutating func marks(_ scene: PlotScene, tile index: Int, at origin: CGPoint, clip: CGRect?) {
            guard scene.scaled else { return }
            let place = CGAffineTransform(translationX: origin.x, y: origin.y + scene.plotTop)
            let shown = scene.layers.indices.filter { scene.layers[$0].maskOf == nil }
            if scene.blends {
                // A mask's marks not, as the view's group draws them.
                let drawn = shown.flatMap { layer(scene, $0, tile: index, place: place) }
                items.append(Item(kind: .group(drawn, mask: nil), clip: clip))
                return
            }
            let masked = Set(scene.layers.compactMap(\.maskOf))
            var grouped: Set<Int> = []
            for number in shown {
                let source = scene.layers[number].source
                guard masked.contains(source) else {
                    for var item in layer(scene, number, tile: index, place: place) {
                        item.clip = clip
                        items.append(item)
                    }
                    continue
                }
                // The group, once, where its first layer is.
                guard grouped.insert(source).inserted else { continue }
                let content = shown.filter { scene.layers[$0].source == source }
                    .flatMap { layer(scene, $0, tile: index, place: place) }
                let mask = scene.layers.indices.filter { scene.layers[$0].maskOf == source }
                    .flatMap { layer(scene, $0, tile: index, place: place) }
                items.append(Item(kind: .group(content, mask: mask), clip: clip))
            }
        }

        /// A layer's marks in a tile as SwiftUI draws them: filled and stroked as the view's layers are; see-through ones
        /// building up where they overlap; in a style that isn't a color, painted with it over each mark's frame (a
        /// line's whole run, or the plot's where the style's aligned with it); with the chart's shadow, blur and blend.
        private func layer(_ scene: PlotScene, _ number: Int, tile index: Int, place: CGAffineTransform) -> [Item] {
            guard let made = scene.path(of: index, layer: number) else { return [] }
            var transform = place
            guard let path = made.copy(using: &transform), !path.isEmpty else { return [] }
            let drawn = scene.layers[number]
            let style = scene.style(of: number)
            let stroke = StrokeStyle(
                lineWidth: style.lineWidth,
                lineCap: style.cap,
                lineJoin: style.join,
                miterLimit: 10,
                dash: style.dash?.map { CGFloat($0.doubleValue) } ?? []
            )
            func shape(_ path: CGPath, fill: CGColor?, stroke color: CGColor?) -> Item {
                let stroked = style.lineWidth > 0 ? color : nil
                return Item(kind: .shape(path: path, fill: fill, evenOdd: false, stroke: stroked, style: stroke))
            }
            var marks: [Item] = []
            if let fill = style.texture, let paint = fill.style.flatMap(ChartValues.shapeStyle) {
                let plot = CGRect(origin: CGPoint(x: place.tx, y: place.ty), size: scene.plotSize)
                // A line is one mark, its run's frame; a joined band one shape; laid over the plot, all of them at once.
                let runs = style.stroked || style.whole || fill.alignsWithPlot ? [path] : Self.marks(path)
                for run in runs {
                    let frame = fill.alignsWithPlot ? plot : run.boundingBoxOfPath
                    var back = CGAffineTransform(translationX: -frame.minX, y: -frame.minY)
                    guard let own = run.copy(using: &back) else { continue }
                    let kind = Item.Kind.styled(path: own, frame: frame, style: paint, stroke: style.stroked ? stroke : nil)
                    marks.append(Item(kind: kind, opacity: fill.opacity))
                }
            } else if drawn.blur != nil {
                // Blurred: the marks in their color, SwiftUI's blur on them.
                let color = scene.traits.resolve(drawn.color)
                marks.append(drawn.mark.filled ? shape(path, fill: color, stroke: nil) : shape(path, fill: nil, stroke: color))
            } else if let fill = style.seeThrough {
                marks = Self.apart(path).map { shape($0, fill: fill, stroke: nil) }
            } else if style.fill != nil || (style.stroke != nil && style.lineWidth > 0) {
                marks.append(shape(path, fill: style.fill, stroke: style.stroke))
            }
            let shadow = drawn.shadow.map {
                Item.Shadow(color: scene.traits.resolve($0.color), radius: $0.radius, x: $0.x, y: $0.y)
            }
            let blend = drawn.look.blend.map(Self.blendMode)
            guard shadow != nil || drawn.blur != nil || blend != nil else { return marks }
            // The effects on the layer as a whole, as its view's layer has them.
            var whole = marks.count == 1 ? marks[0] : Item(kind: .group(marks, mask: nil))
            (whole.shadow, whole.blur, whole.blend) = (shadow, drawn.blur, blend)
            return [whole]
        }

        private mutating func shape(
            _ path: CGPath,
            _ place: CGAffineTransform,
            fill: CGColor?,
            evenOdd: Bool,
            stroke: CGColor?,
            style: StrokeStyle,
            _ opacity: Double,
            _ clip: CGRect?
        ) {
            var transform = place
            guard let placed = path.copy(using: &transform) else { return }
            let kind = Item.Kind.shape(path: placed, fill: fill, evenOdd: evenOdd, stroke: stroke, style: style)
            items.append(Item(kind: kind, opacity: opacity, clip: clip))
        }
    }

    /// An `EngineDrawing` drawn, `size` big, each thing where it stood.
    struct EngineDrawingView: View {
        var drawing: EngineDrawing

        var body: some View {
            EngineDrawingItems(items: drawing.items)
                .frame(width: drawing.size.width, height: drawing.size.height, alignment: .topLeading)
                .accessibilityHidden(true)
        }
    }

    /// Items drawn in order, each over the last, in the drawing's points.
    struct EngineDrawingItems: View {
        var items: [EngineDrawing.Item]

        var body: some View {
            ZStack(alignment: .topLeading) {
                ForEach(items.indices, id: \.self) { index in EngineDrawingItem(item: items[index]) }
            }
        }
    }

    /// One item drawn, with its effects: nothing more than what it needs, as a clip, an opacity or an effect is a
    /// layer of its own where it's drawn.
    struct EngineDrawingItem: View {
        var item: EngineDrawing.Item

        var body: some View {
            let drawn = Self.effects(Self.drawn(item), item)
            if let clip = item.clip {
                drawn.opacity(item.opacity).clipShape(Cut(rect: clip))
            } else if item.opacity < 1 {
                drawn.opacity(item.opacity)
            } else {
                drawn
            }
        }

        /// Its shadow, blur and blend, as the chart wrote them; a group composited first, as one.
        @ViewBuilder private static func effects(_ view: some View, _ item: EngineDrawing.Item) -> some View {
            if item.shadow == nil, item.blur == nil, item.blend == nil {
                view
            } else {
                view
                    .compositingGroup()
                    .shadow(
                        color: item.shadow.map { Color(cgColor: $0.color) } ?? .clear,
                        radius: item.shadow?.radius ?? 0,
                        x: item.shadow?.x ?? 0,
                        y: item.shadow?.y ?? 0
                    )
                    .blur(radius: item.blur ?? 0)
                    .blendMode(item.blend ?? .normal)
            }
        }

        @ViewBuilder private static func drawn(_ item: EngineDrawing.Item) -> some View {
            switch item.kind {
            case .shape(let path, let fill, let evenOdd, let stroke, let style):
                ZStack {
                    if let fill { Path(path).fill(Color(cgColor: fill), style: FillStyle(eoFill: evenOdd)) }
                    if let stroke { Path(path).stroke(Color(cgColor: stroke), style: style) }
                }
            case .styled(let path, let frame, let style, let stroke):
                // The style over the frame, as SwiftUI lays it over a shape's: its unit points the frame's.
                Group {
                    if let stroke {
                        Placed(path: Path(path)).stroke(style, style: stroke)
                    } else {
                        Placed(path: Path(path)).fill(style)
                    }
                }
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
            case .text(let string, let font, let color, let size, let alignment):
                Text(string).font(Font(font)).foregroundStyle(Color(cgColor: color))
                    .fixedSize()
                    .frame(width: size.width, height: size.height, alignment: alignment)
                    .rotationEffect(.degrees(item.angle))
                    .position(item.center)
            case .gradient(let stops, let start, let end, let size):
                Rectangle().fill(LinearGradient(stops: stops, startPoint: start, endPoint: end))
                    .frame(width: size.width, height: size.height)
                    .rotationEffect(.degrees(item.angle))
                    .position(item.center)
            case .group(let items, let mask):
                if let mask {
                    EngineDrawingItems(items: items).compositingGroup().mask { EngineDrawingItems(items: mask) }
                } else {
                    EngineDrawingItems(items: items).compositingGroup()
                }
            }
        }

        /// A path where it stands in its frame, whatever the frame.
        private struct Placed: Shape {
            var path: Path
            func path(in bounds: CGRect) -> Path { path }
        }

        /// Cut to `rect`.
        private struct Cut: Shape {
            var rect: CGRect
            func path(in bounds: CGRect) -> Path { Path(rect) }
        }
    }
#endif
