#if canImport(SwiftUI)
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

    /// What the engine draws, as SwiftUI draws it, for where its views can't be (`cardDrawsIntoImage`, a widget, off iOS):
    /// shapes as paths, words as text, gradients as gradients, each where it stands, rather than a picture of them.
    /// What's handed on is a few paths and words, not an image's pixels (iOS 27: a Lock Screen's chart 1.3 MB as a
    /// picture at 3x), drawn by the system as it draws the rest of the card, in any light, at any scale. Marks it can't
    /// follow (a mask, a shadow, a style that isn't a color) are drawn as a picture where they stand, alone.
    struct EngineDrawing {
        /// One thing drawn, where it stands in the drawing, as much seen as `opacity` says, cut to `clip` where it is.
        struct Item {
            enum Kind {
                case shape(path: CGPath, fill: CGColor?, evenOdd: Bool, stroke: CGColor?, style: StrokeStyle)
                case text(String, font: CTFont, color: CGColor, size: CGSize, alignment: Alignment)
                case gradient(stops: [Gradient.Stop], start: UnitPoint, end: UnitPoint, size: CGSize)
                case picture(CGImage, size: CGSize, scale: CGFloat)
            }
            var kind: Kind
            /// Where its middle stands, and how it's turned, for what isn't a path.
            var center = CGPoint.zero
            var angle = 0.0
            var opacity = 1.0
            var clip: CGRect?
        }

        var size: CGSize
        var items: [Item] = []
    }

    #if !os(watchOS)
        // Marks drawn as a picture where they stand (`PlotScene.marksLayer`): their layers, made as the view makes
        // them, walked as they'd show.
        extension EngineDrawing {
            private mutating func walk(_ layer: CALayer, root: CALayer, opacity: Double, clip: CGRect?, scale: CGFloat)
            {
                guard !layer.isHidden, layer.opacity > 0 else { return }
                let opacity = opacity * Double(layer.opacity)
                let place = Place(layer, in: root)
                // What it can't be followed in, drawn as a picture where it stands: a mask, a shadow, its own drawing.
                if layer.mask != nil || layer.shadowOpacity > 0 || layer is MarksLayer.Canvas || layer is MarksLayer.Group {
                    picture(layer, place, opacity: opacity, clip: clip, scale: scale)
                    return
                }
                switch layer {
                case let marks as MarksLayer where marks.fill != nil && marks.texture == nil:
                    // See-through marks, each over the others where they overlap, as the layer draws them: those apart
                    // filled as one, as they'd draw alike.
                    if let path = marks.path, let fill = marks.fill {
                        for group in marks.whole ? (path.isEmpty ? [] : [path]) : Self.apart(path) {
                            shape(
                                group,
                                place,
                                fill: fill,
                                evenOdd: false,
                                stroke: nil,
                                style: StrokeStyle(),
                                opacity,
                                clip
                            )
                        }
                    }
                    return
                case let shape as CAShapeLayer:
                    if let path = shape.path,
                        shape.fillColor != nil || (shape.strokeColor != nil && shape.lineWidth > 0)
                    {
                        let style = StrokeStyle(
                            lineWidth: shape.lineWidth,
                            lineCap: Self.cap(shape.lineCap),
                            lineJoin: Self.join(shape.lineJoin),
                            miterLimit: shape.miterLimit,
                            dash: shape.lineDashPattern?.map { CGFloat($0.doubleValue) } ?? [],
                            dashPhase: shape.lineDashPhase
                        )
                        self.shape(
                            path,
                            place,
                            fill: shape.fillColor,
                            evenOdd: shape.fillRule == .evenOdd,
                            stroke: shape.lineWidth > 0 ? shape.strokeColor : nil,
                            style: style,
                            opacity,
                            clip
                        )
                    }
                default: break
                }
                // What's in it, cut to it where it cuts what's in it to its bounds.
                let inner = layer.masksToBounds ? Self.cut(clip, layer.convert(layer.bounds, to: root)) : clip
                for sublayer in layer.sublayers ?? [] {
                    walk(sublayer, root: root, opacity: opacity, clip: inner, scale: scale)
                }
            }

            private mutating func shape(
                _ path: CGPath,
                _ place: Place,
                fill: CGColor?,
                evenOdd: Bool,
                stroke: CGColor?,
                style: StrokeStyle,
                _ opacity: Double,
                _ clip: CGRect?
            ) {
                var transform = place.transform
                guard let placed = path.copy(using: &transform) else { return }
                // A stroke turned or scaled along with its path.
                var style = style
                let stretch = (transform.a * transform.a + transform.b * transform.b).squareRoot()
                if abs(stretch - 1) > 1e-6 {
                    style.lineWidth *= stretch
                    style.dash = style.dash.map { $0 * stretch }
                    style.dashPhase *= stretch
                }
                let kind = Item.Kind.shape(path: placed, fill: fill, evenOdd: evenOdd, stroke: stroke, style: style)
                items.append(Item(kind: kind, opacity: opacity, clip: clip))
            }

            /// A layer drawn as a picture where it stands, its shadow and what it draws past its bounds with it; a marks
            /// layer's own drawing (a style laid over its marks) only as far as its marks reach.
            private mutating func picture(
                _ layer: CALayer,
                _ place: Place,
                opacity: Double,
                clip: CGRect?,
                scale: CGFloat
            ) {
                let reach = layer.shadowOpacity > 0 ? layer.shadowRadius * 3 + 2 : 0
                var drawn = layer.bounds.insetBy(dx: -reach, dy: -reach).union(layer.bounds)
                if let canvas = layer as? MarksLayer.Canvas, let marks = canvas.owner?.path {
                    let reached = marks.boundingBoxOfPath.offsetBy(dx: MarksLayer.reach, dy: MarksLayer.reach).insetBy(
                        dx: -2,
                        dy: -2
                    )
                    drawn = drawn.intersection(reached)
                }
                guard drawn.width > 0, drawn.height > 0, drawn.width * drawn.height < 4_000_000 else { return }
                func display(_ layer: CALayer) {
                    layer.displayIfNeeded()
                    layer.sublayers?.forEach(display)
                }
                display(layer)
                #if canImport(UIKit)
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = scale
                    format.opaque = false
                    let image = UIGraphicsImageRenderer(bounds: drawn, format: format).image {
                        layer.render(in: $0.cgContext)
                    }
                    guard let picture = image.cgImage else { return }
                #else
                    // Top down, as UIKit's are.
                    let (width, height) = (
                        Int((drawn.width * scale).rounded(.up)), Int((drawn.height * scale).rounded(.up))
                    )
                    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                        let context = CGContext(
                            data: nil,
                            width: width,
                            height: height,
                            bitsPerComponent: 8,
                            bytesPerRow: 0,
                            space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                        )
                    else { return }
                    context.translateBy(x: 0, y: CGFloat(height))
                    context.scaleBy(x: scale, y: -scale)
                    context.translateBy(x: -drawn.minX, y: -drawn.minY)
                    layer.render(in: context)
                    guard let picture = context.makeImage() else { return }
                #endif
                items.append(
                    Item(
                        kind: .picture(picture, size: drawn.size, scale: scale),
                        center: place.center(of: drawn),
                        angle: place.angle,
                        opacity: opacity,
                        clip: clip
                    )
                )
            }

            // MARK: Where things stand

            /// How a layer's own points stand in the drawing.
            private struct Place {
                var transform: CGAffineTransform

                init(_ layer: CALayer, in root: CALayer) {
                    let origin = layer.convert(CGPoint.zero, to: root)
                    let across = layer.convert(CGPoint(x: 1, y: 0), to: root)
                    let down = layer.convert(CGPoint(x: 0, y: 1), to: root)
                    transform = CGAffineTransform(
                        a: across.x - origin.x,
                        b: across.y - origin.y,
                        c: down.x - origin.x,
                        d: down.y - origin.y,
                        tx: origin.x,
                        ty: origin.y
                    )
                }

                func center(of rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY).applying(transform) }

                /// How far it's turned, in degrees.
                var angle: Double { atan2(transform.b, transform.a) * 180 / .pi }
            }

            private static func cut(_ clip: CGRect?, _ rect: CGRect) -> CGRect {
                clip.map { $0.intersection(rect) } ?? rect
            }

            private static func cap(_ cap: CAShapeLayerLineCap) -> CGLineCap {
                switch cap {
                case .round: .round
                case .square: .square
                default: .butt
                }
            }

            private static func join(_ join: CAShapeLayerLineJoin) -> CGLineJoin {
                switch join {
                case .round: .round
                case .bevel: .bevel
                default: .miter
                }
            }
        }
    #endif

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
        /// scrolls. Marks drawn as a picture where the view's are (a mask, a shadow, a style that isn't a color) are made
        /// as the view makes them and drawn so, alone.
        init(_ scene: PlotScene, scale: CGFloat) {
            self.init(size: scene.bounds)
            // Colors that aren't resolved for the traits read as they would where the view is.
            scene.traits.asCurrent { MainActor.assumeIsolated { draw(scene, scale: scale) } }
        }

        private mutating func draw(_ scene: PlotScene, scale: CGFloat) {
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
                marks(scene, tile: index, at: origin, clip: cut, scale: scale)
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

        /// A tile's marks, layer by layer: paths filled and stroked as the view's are; a group with a mask, or marks
        /// with a shadow, blurred or styled with what isn't a color, made as the view makes them and drawn as their
        /// layers are.
        private mutating func marks(
            _ scene: PlotScene,
            tile index: Int,
            at origin: CGPoint,
            clip: CGRect?,
            scale: CGFloat
        ) {
            guard scene.scaled else { return }
            let place = CGAffineTransform(translationX: origin.x, y: origin.y + scene.plotTop)
            #if !os(watchOS)
                let masked = Set(scene.layers.compactMap(\.maskOf))
                var grouped: Set<Int> = []
                // Made layers stand in a tile where the view's would, for their places to be read as theirs are.
                var made: (root: CALayer, tile: CALayer)?
                func tile() -> (root: CALayer, tile: CALayer) {
                    if let made { return made }
                    let root = CALayer()
                    root.frame = CGRect(origin: .zero, size: scene.bounds)
                    let tile = CALayer()
                    tile.frame = CGRect(
                        x: origin.x,
                        y: origin.y,
                        width: scene.plotSize.width,
                        height: scene.bounds.height
                    )
                    root.addSublayer(tile)
                    made = (root, tile)
                    return (root, tile)
                }
                // Marks blended with those under them (`blendMode(_:)`): one picture, as the view draws them.
                if scene.blends {
                    let (root, tile) = tile()
                    _ = scene.markLayers(tile: index, in: tile)
                    for group in tile.sublayers ?? [] where group is MarksLayer.Group {
                        walk(group, root: root, opacity: 1, clip: clip, scale: scale)
                    }
                    return
                }
            #endif
            for number in scene.layers.indices where scene.layers[number].maskOf == nil {
                let style = scene.style(of: number)
                #if !os(watchOS)
                    if drawsLayers(
                        scene,
                        number,
                        style,
                        tile: index,
                        masked: masked,
                        grouped: &grouped,
                        in: tile,
                        clip: clip,
                        scale: scale
                    ) {
                        continue
                    }
                #endif
                guard let path = scene.path(of: index, layer: number) else { continue }
                if let fill = style.seeThrough {
                    for group in Self.apart(path) {
                        shape(group, place, fill: fill, evenOdd: false, stroke: nil, style: StrokeStyle(), 1, clip)
                    }
                    continue
                }
                guard style.fill != nil || (style.stroke != nil && style.lineWidth > 0) else { continue }
                let stroke = StrokeStyle(
                    lineWidth: style.lineWidth,
                    lineCap: style.cap,
                    lineJoin: style.join,
                    miterLimit: 10,
                    dash: style.dash?.map { CGFloat($0.doubleValue) } ?? []
                )
                let stroked = style.lineWidth > 0 ? style.stroke : nil
                shape(path, place, fill: style.fill, evenOdd: false, stroke: stroked, style: stroke, 1, clip)
            }
        }

        #if !os(watchOS)
            /// Draws a layer's marks as the view's layers draw them, where they're drawn as a picture: in a group with a
            /// mask (the group, once, where its first layer is), or with a shadow, blurred or styled with what isn't a
            /// color. Whether it did.
            private mutating func drawsLayers(
                _ scene: PlotScene,
                _ number: Int,
                _ style: PlotScene.Style,
                tile index: Int,
                masked: Set<Int>,
                grouped: inout Set<Int>,
                in made: () -> (root: CALayer, tile: CALayer),
                clip: CGRect?,
                scale: CGFloat
            ) -> Bool {
                let drawn = scene.layers[number]
                if masked.contains(drawn.source) {
                    guard grouped.insert(drawn.source).inserted else { return true }
                    let (root, tile) = made()
                    let group = CALayer()
                    group.frame = tile.bounds
                    let mask = CALayer()
                    for member in scene.layers.indices {
                        if scene.layers[member].maskOf == drawn.source {
                            mask.addSublayer(scene.marksLayer(member, tile: index))
                        } else if scene.layers[member].maskOf == nil, scene.layers[member].source == drawn.source {
                            group.addSublayer(scene.marksLayer(member, tile: index))
                        }
                    }
                    mask.frame = group.bounds
                    group.mask = mask
                    tile.addSublayer(group)
                    walk(group, root: root, opacity: 1, clip: clip, scale: scale)
                    return true
                }
                guard style.shadow != nil || style.texture != nil || style.blurred != nil else { return false }
                let (root, tile) = made()
                let marks = scene.marksLayer(number, tile: index)
                tile.addSublayer(marks)
                walk(marks, root: root, opacity: 1, clip: clip, scale: scale)
                return true
            }
        #endif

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
            ZStack(alignment: .topLeading) {
                ForEach(drawing.items.indices, id: \.self) { index in
                    let item = drawing.items[index]
                    // Nothing more than what each needs: a clip or an opacity is a layer of its own where it's drawn.
                    if let clip = item.clip {
                        Self.drawn(item).opacity(item.opacity).clipShape(Cut(rect: clip))
                    } else if item.opacity < 1 {
                        Self.drawn(item).opacity(item.opacity)
                    } else {
                        Self.drawn(item)
                    }
                }
            }
            .frame(width: drawing.size.width, height: drawing.size.height, alignment: .topLeading)
            .accessibilityHidden(true)
        }

        @ViewBuilder private static func drawn(_ item: EngineDrawing.Item) -> some View {
            switch item.kind {
            case .shape(let path, let fill, let evenOdd, let stroke, let style):
                ZStack {
                    if let fill { Path(path).fill(Color(cgColor: fill), style: FillStyle(eoFill: evenOdd)) }
                    if let stroke { Path(path).stroke(Color(cgColor: stroke), style: style) }
                }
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
            case .picture(let image, let size, let scale):
                Image(decorative: image, scale: scale).resizable()
                    .frame(width: size.width, height: size.height)
                    .rotationEffect(.degrees(item.angle))
                    .position(item.center)
            }
        }

        /// Cut to `rect`.
        private struct Cut: Shape {
            var rect: CGRect
            func path(in bounds: CGRect) -> Path { Path(rect) }
        }
    }
#endif
