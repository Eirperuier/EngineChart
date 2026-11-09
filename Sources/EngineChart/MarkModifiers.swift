#if canImport(SwiftUI)
    public import SwiftUI

    // A mark's modifiers, Swift Charts' (`foregroundStyle`, `symbol`, `annotation`…) and the engine's own (`joined`,
    // `blendMode`), each written on every mark the content holds.
    extension ChartContent {
        public func foregroundStyle(_ color: Color) -> some ChartContent { modified("foregroundStyle", ["style": .color(color)]) }

        public func foregroundStyle(_ style: ChartShapeStyle) -> some ChartContent {
            modified("foregroundStyle", ["style": style.value])
        }

        /// Styled by a value: a series of its own for each, in the chart's colors in turn.
        public func foregroundStyle(by value: PlottableValue) -> some ChartContent {
            modified("foregroundStyle", ["by": value.value])
        }

        public func opacity(_ value: Double) -> some ChartContent { modified("opacity", ["value": .number(value)]) }

        public func cornerRadius(_ radius: CGFloat) -> some ChartContent {
            modified("cornerRadius", ["radius": .number(radius)])
        }

        public func lineStyle(_ style: StrokeStyle) -> some ChartContent { modified("lineStyle", ["style": .stroke(style)]) }

        /// Dashed by a value: a line of its own for each, each dashed in turn.
        public func lineStyle(by value: PlottableValue) -> some ChartContent { modified("lineStyle", ["by": value.value]) }

        public func interpolationMethod(_ method: InterpolationMethod) -> some ChartContent {
            modified("interpolationMethod", ["method": method.value])
        }

        public func symbol(_ symbol: ChartSymbolShape) -> some ChartContent { modified("symbol", ["symbol": symbol.value]) }

        public func symbol(by value: PlottableValue) -> some ChartContent { modified("symbol", ["by": value.value]) }

        /// A view at each point in place of its shape (`Circle().strokeBorder(…).frame(width: 8, height: 8)`), in the
        /// chart's ink where it says no color.
        public func symbol(@ViewBuilder _ symbol: @escaping () -> some View) -> some ChartContent {
            let views = ChartViews(key: ChartKeys.next()) { _ in AnyView(symbol()) }
            return modified { _ in ChartModifier(name: "symbol", content: ["content": []], views: ["content": views]) }
        }

        /// A point's area in square points (Swift Charts' is 50, a circle 8 points across).
        public func symbolSize(_ size: CGFloat) -> some ChartContent { modified("symbolSize", ["size": .number(size)]) }

        public func symbolSize(by value: PlottableValue) -> some ChartContent { modified("symbolSize", ["by": value.value]) }

        /// Side by side with the other values' marks at one place, rather than stacked.
        public func position(by value: PlottableValue, axis: Axis? = nil, span: MarkDimension = .automatic)
            -> some ChartContent
        {
            modified(
                "position",
                [
                    "by": value.value, "axis": axis.map { .member("Axis", $0 == .horizontal ? "horizontal" : "vertical") },
                    "span": span.value,
                ]
            )
        }

        public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent {
            modified("offset", ["x": .number(x), "y": .number(y)])
        }

        public func offset(_ size: CGSize) -> some ChartContent {
            modified(
                "offset",
                ["offset": .member("CGSize", "CGSize", ["width": .number(size.width), "height": .number(size.height)])]
            )
        }

        /// A rectangle's or a bar's edges moved, its start the top: `offset(yStart: 10, yEnd: -10)` takes 10 off its top
        /// and its bottom.
        public func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0)
            -> some ChartContent
        {
            modified(
                "offset",
                ["xStart": .number(xStart), "xEnd": .number(xEnd), "yStart": .number(yStart), "yEnd": .number(yEnd)]
            )
        }

        public func zIndex(_ value: Double) -> some ChartContent { modified("zIndex", ["value": .number(value)]) }

        public func shadow(color: Color = .black.opacity(0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0)
            -> some ChartContent
        {
            modified("shadow", ["color": .color(color), "radius": .number(radius), "x": .number(x), "y": .number(y)])
        }

        public func blur(radius: CGFloat) -> some ChartContent { modified("blur", ["radius": .number(radius)]) }

        /// Each mark the shape in its frame: a rectangle (rounded or not), a capsule, a circle or an ellipse as the
        /// engine cuts it; any other shape as SwiftUI does where Swift Charts draws.
        public func clipShape(_ shape: some Shape) -> some ChartContent {
            modified("clipShape", ["shape": Self.shape(shape)])
        }

        private static func shape(_ shape: some Shape) -> ChartValue {
            let made = ChartMade(shape: { AnyShape(shape) })
            switch shape {
            case let rounded as RoundedRectangle:
                return .member("Shape", "RoundedRectangle", ["cornerRadius": .number(rounded.cornerSize.width)], made: made)
            case let uneven as UnevenRoundedRectangle:
                let radii = uneven.cornerRadii
                return .member(
                    "Shape",
                    "UnevenRoundedRectangle",
                    [
                        "topLeadingRadius": .number(radii.topLeading), "bottomLeadingRadius": .number(radii.bottomLeading),
                        "bottomTrailingRadius": .number(radii.bottomTrailing), "topTrailingRadius": .number(radii.topTrailing),
                    ],
                    made: made
                )
            case is Rectangle: return .member("Shape", "Rectangle", made: made)
            case is Circle: return .member("Shape", "Circle", made: made)
            case is Ellipse: return .member("Shape", "Ellipse", made: made)
            case is Capsule: return .member("Shape", "Capsule", made: made)
            default: return .member("Shape", "·shape \(ChartKeys.next())", made: made)
            }
        }

        /// Its style laid over the plot rather than each mark's frame.
        public func alignsMarkStylesWithPlotArea(_ aligns: Bool = true) -> some ChartContent {
            modified("alignsMarkStylesWithPlotArea", ["aligns": .bool(aligns)])
        }

        /// Shown only where `content`'s marks are.
        public func mask(@ChartContentBuilder content: () -> some ChartContent) -> some ChartContent {
            let masks = content()
            return modified { place in
                ChartModifier(name: "mask", content: ["content": masks.chartNodes(in: place.at(-1))])
            }
        }

        /// A view by each mark, where `position` says, as Swift Charts places it and keeps it in the chart.
        public func annotation(
            position: AnnotationPosition = .automatic,
            alignment: Alignment = .center,
            spacing: CGFloat? = nil,
            overflowResolution: AnnotationOverflowResolution? = nil,
            @ViewBuilder content: @escaping () -> some View
        ) -> some ChartContent {
            let views = ChartViews(key: ChartKeys.next()) { _ in AnyView(content()) }
            let arguments: [String: ChartValue?] = [
                "position": position.value, "alignment": .alignment(alignment), "spacing": spacing.map { .number($0) },
                "overflowResolution": overflowResolution?.value,
            ]
            return modified { _ in
                ChartModifier(
                    name: "annotation",
                    arguments: arguments.compactMapValues { $0 },
                    content: ["content": []],
                    views: ["content": views]
                )
            }
        }

        public func accessibilityLabel(_ label: String) -> some ChartContent {
            modified("accessibilityLabel", ["label": .string(label)])
        }

        public func accessibilityValue(_ value: String) -> some ChartContent {
            modified("accessibilityValue", ["value": .string(value)])
        }

        public func accessibilityHidden(_ hidden: Bool) -> some ChartContent {
            modified("accessibilityHidden", ["hidden": .bool(hidden)])
        }

        // MARK: Beyond Swift Charts

        /// Rectangles drawn as one band in their style, each grown `outset` points and rounded `cornerRadius`, each
        /// bridged to the next along x where they meet, as Health draws behind a night's sleep stages; `by:` a band for
        /// each value. Swift Charts draws them apart.
        public func joined(by value: PlottableValue? = nil, outset: CGFloat = 1.5, cornerRadius: CGFloat = 5)
            -> some ChartContent
        {
            modified("joined", ["by": value?.value, "outset": .number(outset), "cornerRadius": .number(cornerRadius)])
        }

        /// The chart's marks and axes cut out around this mark's annotation, `width` points across its outline, as
        /// Health writes a value over its marks. Swift Charts draws the annotation over them.
        public func annotationKnockout(width: CGFloat = 8) -> some ChartContent {
            modified("annotationKnockout", ["width": .number(width)])
        }

        /// Blended with the chart's marks drawn before them, as a view's blend mode blends it, the chart's marks a
        /// picture of their own: an average line `.plusDarker` over bars, a ring's middle `.destinationOut`. Swift Charts
        /// draws them as if `.normal`.
        public func blendMode(_ mode: BlendMode) -> some ChartContent { modified("blendMode", ["mode": .blendMode(mode)]) }
    }
#endif
