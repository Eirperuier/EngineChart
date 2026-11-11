#if !os(watchOS)
    import CoreGraphics
    import QuartzCore
    #if canImport(UIKit)
        import UIKit
    #endif

    /// A layer's marks each filled on its own, so see-through ones build up where they overlap (a shape
    /// layer fills them as one); or, `blurred`, only their shadow, its outline the marks' (a line's
    /// stroked as wide as it's drawn). Drawn on a canvas reaching past the plot, as marks do. A material's blur is
    /// the system's own, over the canvas, a view's for each mark (`backdrop`).
    final class MarksLayer: CAShapeLayer {
        var fill: CGColor? {
            didSet { if fill != nil, canvas.superlayer == nil { addSublayer(canvas) } }
        }
        /// A style laid over each mark's frame (a line's whole run), or the plot's; lines stroked as drawn.
        var texture: ChartSeries.Fill? {
            didSet { if texture != nil, canvas.superlayer == nil { addSublayer(canvas) } }
        }
        var stroked = false
        /// Its marks one shape, filled at once (a joined band, `joined(outset:cornerRadius:)`): not built up where its
        /// parts overlap.
        var whole = false
        var blurred: Double?
        /// Whether a material blurs what's under the marks, as SwiftUI's does: not where they're drawn into a picture
        /// (blended, `Group`) or are a mask, which see nothing under them; there its color over nothing.
        var backdrops = true
        private let canvas = Canvas()
        #if canImport(UIKit)
            /// A material's blur: the system's, of whatever is under each mark, a view for each over its frame (a line's
            /// run, the plot where it's aligned), as SwiftUI blurs each within its own; views not in the views, their
            /// layers in this one, so they move, scale and go with the marks.
            private var backdrop: [UIVisualEffectView] = []
            /// A material's inner shadow, over its blur.
            private var over: Canvas?
        #endif
        /// How far past the plot marks reach: the biggest symbol's half and then some.
        static let reach = 48.0

        override init() {
            super.init()
            canvas.owner = self
        }

        override init(layer: Any) {
            super.init(layer: layer)
        }

        required init?(coder: NSCoder) { fatalError() }

        override var path: CGPath? {
            didSet {
                if let blurred, let path {
                    shadowPath =
                        blurred > 0
                        ? path.copy(
                            strokingWithWidth: blurred,
                            lineCap: lineCap == .round ? .round : .butt,
                            lineJoin: .round,
                            miterLimit: 10
                        )
                        : path
                }
                guard fill != nil || texture != nil else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                canvas.frame = bounds.insetBy(dx: -Self.reach, dy: -Self.reach)
                canvas.contentsScale = contentsScale
                showBackdrop()
                CATransaction.commit()
                canvas.setNeedsDisplay()
            }
        }

        /// A material's blur where the marks are now; none without one.
        private func showBackdrop() {
            #if canImport(UIKit)
                guard backdrops, let texture, let paint = texture.paint, let material = paint.material,
                    texture.opacity * paint.opacity >= 1, let path
                else {
                    for view in backdrop { view.layer.removeFromSuperlayer() }
                    over?.removeFromSuperlayer()
                    (backdrop, over) = ([], nil)
                    return
                }
                // Each mark in its frame, as the canvas lays a style (`Canvas.draw`).
                let marks: [(frame: CGRect, shape: CGPath)] =
                    if stroked {
                        [(path.boundingBoxOfPath, outline(of: path))]
                    } else if whole {
                        [(path.boundingBoxOfPath, path)]
                    } else {
                        EngineDrawing.marks(path).map { ($0.boundingBoxOfPath, $0) }
                    }
                let plot = CGRect(origin: .zero, size: bounds.size)
                // Laid out on the main thread, as the layers are: UIKit's views say so, layers don't.
                nonisolated(unsafe) let (owner, laid) = (self, marks)
                let (dark, aligned) = (paint.dark, texture.alignsWithPlot)
                MainActor.assumeIsolated {
                    while owner.backdrop.count > laid.count { owner.backdrop.removeLast().layer.removeFromSuperlayer() }
                    for (index, mark) in laid.enumerated() {
                        let view: UIVisualEffectView
                        if index < owner.backdrop.count {
                            view = owner.backdrop[index]
                        } else {
                            // A layer's style doesn't change: a new one is a new layer.
                            view = UIVisualEffectView(effect: UIBlurEffect(style: material.blur))
                            owner.insertSublayer(view.layer, above: owner.backdrop.last?.layer ?? owner.canvas)
                            owner.backdrop.append(view)
                        }
                        // Not in the views, it has no traits but its own.
                        view.overrideUserInterfaceStyle = dark ? .dark : .light
                        let frame = aligned ? plot : mark.frame
                        view.frame = frame
                        // Shown through the mark's shape, where it isn't its frame.
                        var rect = CGRect.zero
                        if mark.shape.isRect(&rect), rect.standardized == frame {
                            view.mask = nil
                        } else {
                            var moved = CGAffineTransform(translationX: -frame.minX, y: -frame.minY)
                            let mask = view.mask as? ShapeView ?? ShapeView()
                            mask.frame = view.bounds
                            (mask.layer as? CAShapeLayer)?.path = mark.shape.copy(using: &moved)
                            view.mask = mask
                        }
                    }
                }
                if paint.shadow?.inner == true {
                    let over = over ?? Canvas()
                    if self.over == nil {
                        over.owner = self
                        over.part = .innerShadow
                        insertSublayer(over, above: backdrop.last?.layer)
                        self.over = over
                    }
                    over.frame = canvas.frame
                    over.contentsScale = contentsScale
                    over.setNeedsDisplay()
                } else {
                    over?.removeFromSuperlayer()
                    over = nil
                }
            #endif
        }

        /// Whether the marks' material is the system's blur, the canvas under it drawing only its shadow.
        var showsBackdrop: Bool {
            #if canImport(UIKit)
                !backdrop.isEmpty
            #else
                false
            #endif
        }

        #if canImport(UIKit)
            /// A view whose layer is a shape: a material's mask.
            private final class ShapeView: UIView {
                override class var layerClass: AnyClass { CAShapeLayer.self }
            }
        #endif

        final class Canvas: CALayer {
            weak var owner: MarksLayer?
            /// What of a material's it draws around the blur: under it, the shadow dropped; over it, the shadow cast in.
            var part = ChartPaint.Part.dropShadow

            override func draw(in context: CGContext) {
                guard let owner, let path = owner.path else { return }
                context.translateBy(x: MarksLayer.reach, y: MarksLayer.reach)
                if let texture = owner.texture {
                    context.setAlpha(texture.opacity * (texture.paint?.opacity ?? 1))
                    if owner.stroked {
                        // A line is one mark: its run's frame, the stroke what's filled.
                        lay(texture, in: context, over: path.boundingBoxOfPath, through: owner.outline(of: path))
                        return
                    }
                }
                if let fill = owner.fill { context.setFillColor(fill) }
                if owner.whole {
                    // Nothing of it here: clipped to nothing would be clipped to nothing at all.
                    guard !path.isEmpty else { return }
                    if let texture = owner.texture {
                        lay(texture, in: context, over: path.boundingBoxOfPath, through: path)
                    } else {
                        context.addPath(path)
                        context.fillPath()
                    }
                    return
                }
                var mark = CGMutablePath()
                func flush() {
                    guard !mark.isEmpty else { return }
                    if let texture = owner.texture {
                        lay(texture, in: context, over: mark.boundingBoxOfPath, through: mark)
                    } else {
                        context.addPath(mark)
                        context.fillPath()
                    }
                    mark = CGMutablePath()
                }
                path.applyWithBlock { element in
                    let element = element.pointee
                    let points = element.points
                    switch element.type {
                    case .moveToPoint:
                        flush()
                        mark.move(to: points[0])
                    case .addLineToPoint: mark.addLine(to: points[0])
                    case .addQuadCurveToPoint: mark.addQuadCurve(to: points[1], control: points[0])
                    case .addCurveToPoint: mark.addCurve(to: points[2], control1: points[0], control2: points[1])
                    case .closeSubpath: mark.closeSubpath()
                    @unknown default: break
                    }
                }
                flush()
            }

            /// The style in `frame` (the plot's, aligned), showing through `shape`.
            private func lay(
                _ texture: ChartSeries.Fill,
                in context: CGContext,
                over frame: CGRect,
                through shape: CGPath
            ) {
                let frame = texture.alignsWithPlot ? CGRect(origin: .zero, size: owner?.bounds.size ?? .zero) : frame
                texture.paint?.paint(in: context, over: frame, through: shape, only: owner?.showsBackdrop == true ? part : .whole)
            }
        }

        /// A tile's marks drawn as one picture, layer over layer, each blended with those before it as its
        /// `blendMode(_:)` says, as Health draws a highlight into a picture of its own (HealthVisualization, iOS 27: an
        /// average line plusDarker over the bars in light, a point's middle cut out of what's under it with clear), the
        /// card under the chart as it is. The marks' layers aren't in it: it draws them, reaching past the plot as marks
        /// do, and is moved as they'd be.
        final class Group: CALayer {
            var members: [(marks: CAShapeLayer, blend: CGBlendMode?)] = []

            override func draw(in context: CGContext) {
                for (marks, blend) in members {
                    // A marks layer's canvas drawn now, where it's waiting to be.
                    for sublayer in marks.sublayers ?? [] { sublayer.displayIfNeeded() }
                    context.saveGState()
                    context.translateBy(x: marks.frame.minX - frame.minX, y: marks.frame.minY - frame.minY)
                    if let blend {
                        // Drawn alone, then laid on what's drawn before in its mode.
                        context.setBlendMode(blend)
                        context.beginTransparencyLayer(auxiliaryInfo: nil)
                        marks.render(in: context)
                        context.endTransparencyLayer()
                    } else {
                        marks.render(in: context)
                    }
                    context.restoreGState()
                }
            }
        }

        /// A stroked layer's lines as the area they cover, dashed as drawn.
        func outline(of path: CGPath) -> CGPath {
            let dashed =
                lineDashPattern.map { path.copy(dashingWithPhase: 0, lengths: $0.map { CGFloat($0.doubleValue) }) }
                ?? path
            let cap: CGLineCap = lineCap == .round ? .round : lineCap == .square ? .square : .butt
            let join: CGLineJoin = lineJoin == .round ? .round : lineJoin == .bevel ? .bevel : .miter
            return dashed.copy(strokingWithWidth: lineWidth, lineCap: cap, lineJoin: join, miterLimit: miterLimit)
        }
    }
#endif
