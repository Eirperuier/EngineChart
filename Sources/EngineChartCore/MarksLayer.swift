#if !os(watchOS)
    import CoreGraphics
    import QuartzCore

    /// A layer's marks each filled on its own, so see-through ones build up where they overlap (a shape
    /// layer fills them as one); or, `blurred`, only their shadow, its outline the marks' (a line's
    /// stroked as wide as it's drawn). Drawn on a canvas reaching past the plot, as marks do.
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
        private let canvas = Canvas()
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
                CATransaction.commit()
                canvas.setNeedsDisplay()
            }
        }

        final class Canvas: CALayer {
            weak var owner: MarksLayer?

            override func draw(in context: CGContext) {
                guard let owner, let path = owner.path else { return }
                context.translateBy(x: MarksLayer.reach, y: MarksLayer.reach)
                if let texture = owner.texture {
                    context.setAlpha(texture.opacity)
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
                context.saveGState()
                context.addPath(shape)
                context.clip()
                if let linear = texture.linear {
                    let at = { (point: CGPoint) in
                        CGPoint(x: frame.minX + point.x * frame.width, y: frame.minY + point.y * frame.height)
                    }
                    context.drawLinearGradient(
                        linear.gradient,
                        start: at(linear.start),
                        end: at(linear.end),
                        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                    )
                    context.restoreGState()
                    return
                }
                guard let image = texture.image else {
                    context.restoreGState()
                    return
                }
                // Upright: images are drawn bottom up.
                context.translateBy(x: 0, y: frame.minY + frame.maxY)
                context.scaleBy(x: 1, y: -1)
                context.draw(image, in: frame)
                context.restoreGState()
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
