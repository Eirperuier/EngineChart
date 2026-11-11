#if canImport(SwiftUI) && !os(watchOS)
    import CoreGraphics
    import SwiftUI
    import Synchronization
    import simd
    #if canImport(UIKit)
        import UIKit
    #else
        import AppKit
    #endif

    /// A style that isn't a color as the engine paints it on screen, over a mark's frame (a line's run, or the plot's),
    /// with Core Graphics: worked out from what the card wrote, its colors as they are where it's drawn (a level of the
    /// card's tint light or dark), and painted at any size as it's drawn rather than drawn by SwiftUI into a picture
    /// first. Gradients blend as SwiftUI blends them on iOS, perceptually (Oklab), or in sRGB where
    /// `.colorSpace(.device)` says so; a mesh in sRGB, each patch's colors easing in and out of its corners (iOS 27,
    /// measured in a window, Swift Charts and a shape alike).
    struct ChartPaint {
        enum Kind {
            /// `.tint` (the accent, as the marks' own color), `.separator`, a material, the color under a shadow.
            case color(CGColor)
            /// Its ends shares of the frame.
            case linear(CGGradient, start: CGPoint, end: CGPoint)
            /// Its center a share of the frame, its radii points.
            case radial(CGGradient, center: CGPoint, start: CGFloat, end: CGFloat)
            /// Its center and radii shares of the frame: a circle in a square, stretched with the frame.
            case elliptical(CGGradient, center: CGPoint, start: CGFloat, end: CGFloat)
            /// Around its center, a share of the frame, one turn clockwise from `angle` (radians, 0 trailing).
            case conic(CGGradient, center: CGPoint, angle: CGFloat)
            /// A mesh's colors over the frame, worked out point by point.
            case mesh(CGImage)
        }

        var kind: Kind
        /// `.opacity(_:)` on the style.
        var opacity: CGFloat = 1
        /// `.shadow(_:)` on the style: dropped outside its marks or cast inside them.
        var shadow: Shadow?
        /// A material (`.regularMaterial`…): on screen the system's own blur of what's under the marks, as SwiftUI draws
        /// it (`MarksLayer`); `kind` its color over nothing where that can't be.
        var material: Material?
        /// Drawn in the dark: a material's blur is.
        var dark = false

        enum Material {
            case ultraThin, thin, regular, thick, ultraThick, bar

            init?(_ name: String) {
                switch name {
                case "ultraThinMaterial": self = .ultraThin
                case "thinMaterial": self = .thin
                case "regularMaterial": self = .regular
                case "thickMaterial": self = .thick
                case "ultraThickMaterial": self = .ultraThick
                case "bar": self = .bar
                default: return nil
                }
            }
        }

        /// What of it is painted: all of it, or around a material's blur, its shadow dropped under it or cast in over it.
        enum Part {
            case whole, dropShadow, innerShadow
        }

        struct Shadow {
            var color: CGColor
            var radius: CGFloat
            var x: CGFloat
            var y: CGFloat
            var inner: Bool
        }
    }

    extension ChartPaint {
        /// The style as written, in `traits`; nil for one the engine doesn't know.
        init?(_ style: ChartValue, in traits: ChartTraits) {
            guard case .symbol(let symbol) = style else { return nil }
            let arguments = symbol.arguments
            switch (symbol.type, symbol.name) {
            case (_, "opacity") where ChartValues.color(style) == nil:
                guard let inner = arguments["self"].flatMap({ ChartPaint($0, in: traits) }) else { return nil }
                self = inner
                opacity *= ChartValues.number(arguments["opacity"]) ?? 1
            case (_, "shadow"):
                // On `.foreground`, written without a style before it: the marks' own color, the accent.
                self = arguments["self"].flatMap { ChartPaint($0, in: traits) } ?? ChartPaint(kind: .color(traits.resolve(ChartColor(Color.accentColor))))
                shadow = Self.shadow(arguments["style"], in: traits)
            case (_, "gradient") where arguments["self"] != nil:
                guard let color = ChartValues.color(arguments["self"]), let kind = Self.colorGradient(color, in: traits) else { return nil }
                self.init(kind: kind)
            case ("LinearGradient", _), (_, "linearGradient"):
                guard let gradient = Self.gradient(arguments, in: traits) else { return nil }
                let start = ChartValues.unitPoint(arguments["startPoint"]) ?? .top
                let end = ChartValues.unitPoint(arguments["endPoint"]) ?? .bottom
                self.init(kind: .linear(gradient, start: CGPoint(x: start.x, y: start.y), end: CGPoint(x: end.x, y: end.y)))
            case ("RadialGradient", _), (_, "radialGradient"):
                guard let gradient = Self.gradient(arguments, in: traits) else { return nil }
                let center = ChartValues.unitPoint(arguments["center"]) ?? .center
                self.init(
                    kind: .radial(
                        gradient,
                        center: CGPoint(x: center.x, y: center.y),
                        start: ChartValues.number(arguments["startRadius"]) ?? 0,
                        end: ChartValues.number(arguments["endRadius"]) ?? 100
                    )
                )
            case ("EllipticalGradient", _), (_, "ellipticalGradient"):
                guard let gradient = Self.gradient(arguments, in: traits) else { return nil }
                let center = ChartValues.unitPoint(arguments["center"]) ?? .center
                self.init(
                    kind: .elliptical(
                        gradient,
                        center: CGPoint(x: center.x, y: center.y),
                        start: ChartValues.number(arguments["startRadiusFraction"]) ?? 0,
                        end: ChartValues.number(arguments["endRadiusFraction"]) ?? 0.5
                    )
                )
            case ("AngularGradient", _), (_, "angularGradient"), (_, "conicGradient"):
                guard let kind = Self.conic(arguments, in: traits) else { return nil }
                self.init(kind: kind)
            case ("MeshGradient", _), (_, "meshGradient"):
                guard let image = Self.mesh(arguments, in: traits) else { return nil }
                self.init(kind: .mesh(image))
            default:
                if let color = Self.named(symbol, in: traits) {
                    self.init(kind: .color(color))
                    if symbol.arguments["self"] == nil { material = Material(symbol.name) }
                    #if canImport(UIKit)
                        dark = traits.collection.userInterfaceStyle == .dark
                    #endif
                } else if let color = ChartValues.color(style) {
                    self.init(kind: .color(traits.resolve(ChartColor(color))))
                } else {
                    return nil
                }
            }
        }

        // MARK: Painting

        /// Painted over `frame`, showing through `shape`, its shadow with it, or only `part` of it; the context's own
        /// opacity left as it is.
        func paint(in context: CGContext, over frame: CGRect, through shape: CGPath, only part: Part = .whole) {
            context.saveGState()
            defer { context.restoreGState() }
            guard let shadow else {
                if part == .whole { fill(in: context, over: frame, through: shape) }
                return
            }
            if part == .dropShadow, !shadow.inner {
                // The marks just off to the side, past where they and their shadow reach, their shadow cast back where
                // they are: the shadow alone (much farther and Core Graphics drops them, shadow and all).
                let away = shape.boundingBoxOfPath.maxX + 4 * shadow.radius + abs(shadow.x) + MarksLayer.reach + 1
                context.setShadow(offset: CGSize(width: shadow.x + away, height: shadow.y), blur: 2 * shadow.radius, color: shadow.color)
                context.translateBy(x: -away, y: 0)
                context.addPath(shape)
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fillPath()
                // None under the marks: the blur over them shows what's under them, as SwiftUI's does, not their shadow.
                context.translateBy(x: away, y: 0)
                context.setShadow(offset: .zero, blur: 0, color: nil)
                context.setBlendMode(.clear)
                context.addPath(shape)
                context.fillPath()
                return
            }
            guard part == .whole || (part == .innerShadow && shadow.inner) else { return }
            if shadow.inner {
                if part == .whole { fill(in: context, over: frame, through: shape) }
                // What's outside the marks, cast in: only its shadow shows, inside them.
                context.addPath(shape)
                context.clip()
                set(shadow, on: context)
                let reach = shadow.radius * 3 + abs(shadow.x) + abs(shadow.y) + 1
                let outside = CGMutablePath()
                outside.addRect(shape.boundingBoxOfPath.insetBy(dx: -reach, dy: -reach))
                outside.addPath(shape)
                context.addPath(outside)
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fillPath(using: .evenOdd)
            } else {
                // Its marks as painted, shadowed as one.
                set(shadow, on: context)
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                fill(in: context, over: frame, through: shape)
                context.endTransparencyLayer()
            }
        }

        private func fill(in context: CGContext, over frame: CGRect, through shape: CGPath) {
            context.saveGState()
            defer { context.restoreGState() }
            if case .color(let color) = kind {
                context.addPath(shape)
                context.setFillColor(color)
                context.fillPath()
                return
            }
            context.addPath(shape)
            context.clip()
            let at = { (point: CGPoint) in CGPoint(x: frame.minX + point.x * frame.width, y: frame.minY + point.y * frame.height) }
            let past: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            switch kind {
            case .color: break
            case .linear(let gradient, let start, let end):
                context.drawLinearGradient(gradient, start: at(start), end: at(end), options: past)
            case .radial(let gradient, let center, let start, let end):
                let center = at(center)
                context.drawRadialGradient(gradient, startCenter: center, startRadius: start, endCenter: center, endRadius: end, options: past)
            case .elliptical(let gradient, let center, let start, let end):
                // In the frame's own units, so a circle there is an ellipse here (a line's run along x is flat: kept
                // a hair tall).
                context.translateBy(x: frame.minX, y: frame.minY)
                context.scaleBy(x: max(frame.width, 0.01), y: max(frame.height, 0.01))
                context.drawRadialGradient(gradient, startCenter: center, startRadius: start, endCenter: center, endRadius: end, options: past)
            case .conic(let gradient, let center, let angle):
                // Clockwise here, y running down, as SwiftUI turns.
                CGContextDrawConicGradient(context, gradient, at(center), angle)
            case .mesh(let image):
                // Upright: images are drawn bottom up.
                context.interpolationQuality = .high
                context.translateBy(x: 0, y: frame.minY + frame.maxY)
                context.scaleBy(x: 1, y: -1)
                context.draw(image, in: frame)
            }
        }

        /// A shadow as SwiftUI casts it: its offset as written, down the way y runs here, its blur twice the radius
        /// (a core animation shadow's radius, `PlotScene.shadowSpread`), both in points, a layer's context scaling them
        /// itself (iOS 27, measured against SwiftUI's own: 10 points across is 10, a radius of 3 fades over 6).
        private func set(_ shadow: Shadow, on context: CGContext) {
            context.setShadow(offset: CGSize(width: shadow.x, height: shadow.y), blur: 2 * shadow.radius, color: shadow.color)
        }

        // MARK: Working it out

        /// `.drop(color:radius:x:y:)`, `.inner(…)`: SwiftUI's black at a third where it says no color.
        static func shadow(_ value: ChartValue?, in traits: ChartTraits) -> Shadow? {
            guard case .symbol(let symbol)? = value, symbol.type == "ShadowStyle" else { return nil }
            let arguments = symbol.arguments
            return Shadow(
                color: ChartValues.color(arguments["color"]).map { traits.resolve(ChartColor($0)) } ?? CGColor(gray: 0, alpha: 0.33),
                radius: ChartValues.number(arguments["radius"]) ?? 0,
                x: ChartValues.number(arguments["x"]) ?? 0,
                y: ChartValues.number(arguments["y"]) ?? 0,
                inner: symbol.name == "inner"
            )
        }

        /// SwiftUI's styles that are a color where they're drawn, as UIKit has them (iOS 27, measured: `.separator`
        /// and `.placeholder` UIKit's, `.quinary` half the quaternary label); a material, which blurs what's under it,
        /// as its color over nothing, as see-through as it is (measured on white and black), where its blur can't be.
        static func named(_ symbol: ChartSymbol, in traits: ChartTraits) -> CGColor? {
            guard symbol.arguments["self"] == nil else { return nil }
            let materials = ["ultraThinMaterial": 0.38, "thinMaterial": 0.5, "regularMaterial": 0.63, "thickMaterial": 0.77, "ultraThickMaterial": 0.89]
            #if canImport(UIKit)
                let color: UIColor? =
                    switch symbol.name {
                    case "tint": UIColor(Color.accentColor)
                    case "background": .systemBackground
                    case "separator": .separator
                    case "placeholder": .placeholderText
                    case "link": .link
                    case "quinary": UIColor.quaternaryLabel.fading(to: 0.5)
                    case "bar": .systemBackground
                    default: materials[symbol.name].map { UIColor.secondarySystemBackground.fading(to: $0) }
                    }
            #else
                let color: NSColor? =
                    switch symbol.name {
                    case "tint": NSColor(Color.accentColor)
                    case "background": .textBackgroundColor
                    case "separator": .separatorColor
                    case "placeholder": .placeholderTextColor
                    case "link": .linkColor
                    case "quinary": NSColor.quaternaryLabelColor.fading(to: 0.5)
                    case "bar": .windowBackgroundColor
                    default: materials[symbol.name].map { NSColor.underPageBackgroundColor.fading(to: $0) }
                    }
            #endif
            return color.map(traits.resolve)
        }

        /// `Color.gradient`: from a lighter color at the top to the color 0.7 of the way down, the color from there,
        /// blended in sRGB (iOS 27, measured on eight colors: the top is 0.885 of each sRGB component and 0.197 more,
        /// within 5.5 of 255; white alone darkens on to 0.9 at the bottom).
        static func colorGradient(_ color: Color, in traits: ChartTraits) -> Kind? {
            let (red, green, blue, alpha) = EngineChart.components(color, in: traits)
            let light = { (value: CGFloat) in 0.885 * value + 0.197 }
            guard
                let gradient = CGGradient(
                    colorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB)!,
                    colorComponents: [light(red), light(green), light(blue), alpha, red, green, blue, alpha],
                    locations: [0, 0.7],
                    count: 2
                )
            else { return nil }
            return .linear(gradient, start: CGPoint(x: 0.5, y: 0), end: CGPoint(x: 0.5, y: 1))
        }

        /// A color's sRGB components and its alpha, extended past 0 and 1.
        typealias Components = (red: Double, green: Double, blue: Double, alpha: Double)

        /// A gradient's stops as written, in order, their colors here.
        static func stops(_ arguments: [String: ChartValue], in traits: ChartTraits) -> [(location: Double, color: Components)]? {
            guard let stops = ChartValues.gradient(arguments)?.stops, !stops.isEmpty else { return nil }
            return stops.enumerated()
                .sorted { ($0.element.location, $0.offset) < ($1.element.location, $1.offset) }
                .map { _, stop in
                    let (red, green, blue, alpha) = EngineChart.components(stop.color, in: traits)
                    return (min(max(Double(stop.location), 0), 1), (Double(red), Double(green), Double(blue), Double(alpha)))
                }
        }

        /// Whether a gradient blends perceptually: unless `.colorSpace(.device)` says otherwise.
        static func perceptual(_ arguments: [String: ChartValue]) -> Bool {
            guard case .symbol(let gradient)? = arguments["gradient"], gradient.name == "colorSpace",
                case .symbol(let space)? = gradient.arguments["space"]
            else { return true }
            return space.name == "perceptual"
        }

        static func gradient(_ arguments: [String: ChartValue], in traits: ChartTraits) -> CGGradient? {
            stops(arguments, in: traits).flatMap { gradient($0, perceptual: perceptual(arguments)) }
        }

        /// A gradient through `stops`: in sRGB as they are, or perceptually, blended in Oklab at steps between each
        /// two (a stop where another is, a hard edge, kept so).
        static func gradient(_ stops: [(location: Double, color: Components)], perceptual: Bool) -> CGGradient? {
            guard !perceptual else { return blended(stops) }
            return CGGradient(
                colorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB)!,
                colorComponents: stops.flatMap { [$0.color.red, $0.color.green, $0.color.blue, $0.color.alpha].map { CGFloat($0) } },
                locations: stops.map { CGFloat($0.location) },
                count: stops.count
            )
        }

        private static func blended(_ stops: [(location: Double, color: Components)]) -> CGGradient? {
            // sRGB's curve undone, extended past 0 and 1.
            let linear = { (value: Double) -> Double in
                let size = abs(value)
                return (size <= 0.04045 ? size / 12.92 : pow((size + 0.055) / 1.055, 2.4)) * (value < 0 ? -1 : 1)
            }
            let known = stops.map { stop in
                (location: stop.location, lab: EngineChart.Oklab(linear: (linear(stop.color.red), linear(stop.color.green), linear(stop.color.blue))), alpha: stop.color.alpha)
            }
            var components: [CGFloat] = []
            var locations: [CGFloat] = []
            func add(_ lab: EngineChart.Oklab, _ alpha: Double, at location: Double) {
                let (red, green, blue) = lab.linear
                components += [red, green, blue, alpha].map { CGFloat($0) }
                locations.append(CGFloat(location))
            }
            add(known[0].lab, known[0].alpha, at: known[0].location)
            for (a, b) in zip(known, known.dropFirst()) {
                // 64 steps across the whole, at least 2 between any two.
                let steps = b.location > a.location ? max(Int((64 * (b.location - a.location)).rounded(.up)), 2) : 1
                for step in 1...steps {
                    let share = Double(step) / Double(steps)
                    add(a.lab.mixed(with: b.lab, share), a.alpha + (b.alpha - a.alpha) * share, at: a.location + (b.location - a.location) * share)
                }
            }
            return CGGradient(
                colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
                colorComponents: components,
                locations: locations,
                count: locations.count
            )
        }

        /// An angle as written: `.degrees(…)`, `.radians(…)`, `.zero`; radians.
        static func angle(_ value: ChartValue?) -> Double? {
            guard case .symbol(let symbol)? = value else { return nil }
            if symbol.name == "zero" { return 0 }
            if let degrees = symbol.arguments["degrees"]?.number { return degrees * .pi / 180 }
            return symbol.arguments["radians"]?.number
        }

        /// `AngularGradient`: its stops from `startAngle` to `endAngle` (a whole turn on where it gives no end, as the
        /// catalog says and CardUI draws it); short of a turn, the rest its last color then, halfway on, its first;
        /// past a turn, the last turn alone; from and to the same angle, its first color the half turn on from it and
        /// its last the other half (iOS 27, measured).
        static func conic(_ arguments: [String: ChartValue], in traits: ChartTraits) -> Kind? {
            guard var stops = stops(arguments, in: traits) else { return nil }
            let center = ChartValues.unitPoint(arguments["center"]) ?? .center
            let turn = 2 * Double.pi
            var start = angle(arguments["startAngle"]) ?? 0
            var end = angle(arguments["endAngle"]) ?? start + turn
            if end < start {
                // Turning back: the same, turning on from the end, its stops the other way round.
                (start, end) = (end, start)
                stops = stops.reversed().map { (1 - $0.location, $0.color) }
            }
            let span = end - start
            var turned: [(location: Double, color: Components)]
            if span == 0 {
                turned = [(0, stops[0].color), (0.5, stops[0].color), (0.5, stops[stops.count - 1].color), (1, stops[stops.count - 1].color)]
            } else if span <= turn {
                let share = span / turn
                let middle = share + (1 - share) / 2
                turned = stops.map { ($0.location * share, $0.color) }
                turned += [(share, stops[stops.count - 1].color), (middle, stops[stops.count - 1].color), (middle, stops[0].color), (1, stops[0].color)]
            } else {
                // The last turn: from a turn before the end, the stops along it worked out where they fall.
                let from = (span - turn) / span
                let color = { (at: Double) -> Components in
                    let after = stops.firstIndex { $0.location >= at } ?? stops.count - 1
                    let (a, b) = (stops[max(after - 1, 0)], stops[after])
                    let share = b.location > a.location ? min(max((at - a.location) / (b.location - a.location), 0), 1) : 1
                    return (
                        a.color.red + (b.color.red - a.color.red) * share, a.color.green + (b.color.green - a.color.green) * share,
                        a.color.blue + (b.color.blue - a.color.blue) * share, a.color.alpha + (b.color.alpha - a.color.alpha) * share
                    )
                }
                turned = [(0, color(from))] + stops.filter { $0.location > from }.map { (($0.location - from) / (1 - from), $0.color) }
                start = end - turn
            }
            guard let gradient = gradient(turned, perceptual: perceptual(arguments)) else { return nil }
            return .conic(gradient, center: CGPoint(x: center.x, y: center.y), angle: start)
        }

        /// The side of a mesh's picture, in points worked out: stretched over a mark its colors ease on between them.
        static let meshSide = 96

        /// `MeshGradient(width:height:points:colors:)`: each patch between four points curved through its neighbors
        /// (Catmull-Rom), its colors blended in sRGB, easing out of and into its corners where `smoothsColors` (as
        /// SwiftUI's, iOS 27, measured: 0.157 of the way a quarter across), else straight; worked out point by point,
        /// twice as finely as the picture, each of its points the mean of those in it.
        static func mesh(_ arguments: [String: ChartValue], in traits: ChartTraits) -> CGImage? {
            guard let width = ChartValues.integer(arguments["width"]), let height = ChartValues.integer(arguments["height"]),
                width > 1, height > 1, case .array(let written)? = arguments["points"], case .array(let tints)? = arguments["colors"]
            else { return nil }
            let points = written.compactMap { point -> SIMD2<Double>? in
                guard case .array(let xy) = point, xy.count == 2, let x = xy[0].number, let y = xy[1].number else { return nil }
                return SIMD2(x, y)
            }
            let colors = tints.compactMap { ChartValues.color($0) }.map { color -> SIMD4<Double> in
                let (red, green, blue, alpha) = EngineChart.components(color, in: traits)
                return SIMD4(Double(red), Double(green), Double(blue), Double(alpha))
            }
            guard points.count == width * height, colors.count == points.count else { return nil }
            let smooth = arguments["smoothsColors"].map { $0.isTruthy } ?? true
            // Worked out once for each mesh in its colors here: each tile of a chart asks again.
            let key = Mesh(width: width, points: points, colors: colors, smooth: smooth)
            if let kept = meshes.withLock({ $0[key] }) { return kept }
            guard let image = mesh(key) else { return nil }
            meshes.withLock { kept in
                if kept.count >= 16 { kept.removeAll() }
                kept[key] = image
            }
            return image
        }

        struct Mesh: Hashable {
            var width: Int
            var points: [SIMD2<Double>]
            var colors: [SIMD4<Double>]
            var smooth: Bool
        }

        private static let meshes = Mutex<[Mesh: CGImage]>([:])

        private static func mesh(_ mesh: Mesh) -> CGImage? {
            let (width, points, colors, smooth) = (mesh.width, mesh.points, mesh.colors, mesh.smooth)
            let height = points.count / width
            let point = { (column: Int, row: Int) in points[row * width + column] }
            // Along a row and down a column, through the neighbors on each side, one-sided at the edges.
            let across = { (column: Int, row: Int) in
                (point(min(column + 1, width - 1), row) - point(max(column - 1, 0), row)) / (column > 0 && column < width - 1 ? 2 : 1)
            }
            let down = { (column: Int, row: Int) in
                (point(column, min(row + 1, height - 1)) - point(column, max(row - 1, 0))) / (row > 0 && row < height - 1 ? 2 : 1)
            }
            let side = meshSide
            // Each pixel the mean of the points that fall in it.
            var sums = [SIMD4<Double>](repeating: .zero, count: side * side)
            var counts = [Double](repeating: 0, count: side * side)
            for row in 0..<(height - 1) {
                for column in 0..<(width - 1) {
                    let corners = [point(column, row), point(column + 1, row), point(column, row + 1), point(column + 1, row + 1)]
                    let wide = max(simd_length(corners[1] - corners[0]), simd_length(corners[3] - corners[2]))
                    let tall = max(simd_length(corners[2] - corners[0]), simd_length(corners[3] - corners[1]))
                    let (columns, rows) = (max(Int((wide * Double(side) * 2).rounded(.up)), 2), max(Int((tall * Double(side) * 2).rounded(.up)), 2))
                    let tints = [colors[row * width + column], colors[row * width + column + 1], colors[(row + 1) * width + column], colors[(row + 1) * width + column + 1]]
                    let slopes = [
                        (across(column, row), down(column, row)), (across(column + 1, row), down(column + 1, row)),
                        (across(column, row + 1), down(column, row + 1)), (across(column + 1, row + 1), down(column + 1, row + 1)),
                    ]
                    for j in 0...rows {
                        let v = Double(j) / Double(rows)
                        let (v0, v1, dv0, dv1) = hermite(v)
                        let ease = smooth ? v * v * (3 - 2 * v) : v
                        for i in 0...columns {
                            let u = Double(i) / Double(columns)
                            let (u0, u1, du0, du1) = hermite(u)
                            // A bicubic patch: its corners, and its slopes along and down at each.
                            var at = corners[0] * u0 * v0 + corners[1] * u1 * v0 + corners[2] * u0 * v1 + corners[3] * u1 * v1
                            at += slopes[0].0 * du0 * v0 + slopes[1].0 * du1 * v0 + slopes[2].0 * du0 * v1 + slopes[3].0 * du1 * v1
                            at += slopes[0].1 * u0 * dv0 + slopes[1].1 * u1 * dv0 + slopes[2].1 * u0 * dv1 + slopes[3].1 * u1 * dv1
                            let x = Int((at.x * Double(side)).rounded(.down))
                            let y = Int((at.y * Double(side)).rounded(.down))
                            guard x >= 0, x < side, y >= 0, y < side else { continue }
                            let s = smooth ? u * u * (3 - 2 * u) : u
                            let top = tints[0] + (tints[1] - tints[0]) * s
                            let bottom = tints[2] + (tints[3] - tints[2]) * s
                            let color = simd_clamp(top + (bottom - top) * ease, SIMD4(repeating: 0), SIMD4(repeating: 1))
                            sums[y * side + x] += SIMD4(color.x * color.w, color.y * color.w, color.z * color.w, color.w)
                            counts[y * side + x] += 1
                        }
                    }
                }
            }
            var pixels = [UInt8](repeating: 0, count: side * side * 4)
            for index in 0..<(side * side) where counts[index] > 0 {
                let mean = sums[index] / counts[index] * 255
                (pixels[index * 4], pixels[index * 4 + 1]) = (UInt8(mean.x.rounded()), UInt8(mean.y.rounded()))
                (pixels[index * 4 + 2], pixels[index * 4 + 3]) = (UInt8(mean.z.rounded()), UInt8(mean.w.rounded()))
            }
            guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
            return CGImage(
                width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
            )
        }

        /// Hermite's four weights at `t`: of the start and the end, and of the slopes there.
        private static func hermite(_ t: Double) -> (Double, Double, Double, Double) {
            let (t2, t3) = (t * t, t * t * t)
            return (2 * t3 - 3 * t2 + 1, -2 * t3 + 3 * t2, t3 - 2 * t2 + t, t3 - t2)
        }
    }

    #if canImport(UIKit)
        extension ChartPaint.Material {
            /// The system's blur SwiftUI draws it with (iOS 27, measured in a window over the same stripes, light and dark:
            /// each within 5 of 255 pixel by pixel; ultraThick is thick's there, the bar's the chrome).
            var blur: UIBlurEffect.Style {
                switch self {
                case .ultraThin: .systemUltraThinMaterial
                case .thin: .systemThinMaterial
                case .regular: .systemMaterial
                case .thick, .ultraThick: .systemThickMaterial
                case .bar: .systemChromeMaterial
                }
            }
        }
    #endif
#endif
