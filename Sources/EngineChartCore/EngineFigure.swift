#if canImport(SwiftUI)
    import CoreText
    import SwiftUI
    #if canImport(UIKit)
        import UIKit
    #else
        import AppKit
    #endif

    /// Shapes, words and gradients where they stand, worked out without a view: what one of the engine's small pieces
    /// draws (a legend, a scale's bar, a pie's sectors), as layers on screen on iOS (`EngineFigureView`), as paths and
    /// words anywhere else (`EngineDrawing`).
    struct EngineFigure {
        enum Element {
            /// A shape layer's: its path filled and stroked.
            case shape(path: CGPath, fill: CGColor?, evenOdd: Bool, stroke: CGColor?, style: StrokeStyle)
            /// A layer's background.
            case rect(CGRect, color: CGColor)
            /// A text layer's: its words from its frame's top leading corner, cut short at the end where `truncates`.
            case words(String, font: ChartFont, color: CGColor, frame: CGRect, truncates: Bool)
            /// A gradient layer's: its colors at their locations from `start` to `end`, shares of its frame.
            case gradient(colors: [CGColor], locations: [Double], start: CGPoint, end: CGPoint, frame: CGRect)
        }

        var elements: [Element] = []
    }

    /// One of the engine's pieces drawn as a figure: its figure `size` big, and its size for what it's offered (nil, all
    /// that's offered).
    @MainActor protocol EngineFigureHost {
        func figure(in size: CGSize, traits: ChartTraits) -> EngineFigure
        func size(_ proposal: ProposedViewSize, traits: ChartTraits) -> CGSize?
    }

    extension EngineDrawing {
        /// A figure drawn as its layers would be.
        init(_ figure: EngineFigure, size: CGSize) {
            self.init(size: size)
            for element in figure.elements {
                switch element {
                case .shape(let path, let fill, let evenOdd, let stroke, let style):
                    guard fill != nil || (stroke != nil && style.lineWidth > 0) else { continue }
                    let kind = Item.Kind.shape(
                        path: path,
                        fill: fill,
                        evenOdd: evenOdd,
                        stroke: style.lineWidth > 0 ? stroke : nil,
                        style: style
                    )
                    items.append(Item(kind: kind))
                case .rect(let rect, let color):
                    let kind = Item.Kind.shape(
                        path: CGPath(rect: rect, transform: nil),
                        fill: color,
                        evenOdd: false,
                        stroke: nil,
                        style: StrokeStyle()
                    )
                    items.append(Item(kind: kind))
                case .words(let string, let font, let color, let frame, let truncates):
                    guard !string.isEmpty else { continue }
                    let font = CTFontCreateCopyWithAttributes(font, font.pointSize, nil, nil)
                    let words = truncates ? Self.fitted(string, font: font, width: frame.width) : string
                    let kind = Item.Kind.text(words, font: font, color: color, size: frame.size, alignment: .topLeading)
                    items.append(Item(kind: kind, center: CGPoint(x: frame.midX, y: frame.midY)))
                case .gradient(let colors, let locations, let start, let end, let frame):
                    guard colors.count > 1 else { continue }
                    let stops = zip(colors, locations).map { Gradient.Stop(color: Color(cgColor: $0), location: $1) }
                    let kind = Item.Kind.gradient(
                        stops: stops,
                        start: UnitPoint(x: start.x, y: start.y),
                        end: UnitPoint(x: end.x, y: end.y),
                        size: frame.size
                    )
                    items.append(Item(kind: kind, center: CGPoint(x: frame.midX, y: frame.midY)))
                }
            }
        }
    }

    /// A piece on screen in layers (`EngineFigureView`) where it can be; drawn as paths and words where the card's drawn
    /// into an image (`cardDrawsIntoImage`), by WidgetKit (`cardHostsUIKitViews`), or off iOS, as big as it would be.
    struct EngineFigureShown<Host: EngineFigureHost>: View {
        var host: Host
        @Environment(\.chartDrawsIntoImage) private var drawsIntoImage
        @Environment(\.chartHostsUIKitViews) private var hostsUIKitViews
        @Environment(\.displayScale) private var scale
        @Environment(\.colorScheme) private var scheme
        @Environment(\.dynamicTypeSize) private var typeSize

        var body: some View {
            #if canImport(UIKit) && !os(watchOS)
                if drawsIntoImage || !hostsUIKitViews { drawn } else { EngineFigureRepresented(host: host) }
            #else
                drawn
            #endif
        }

        private var drawn: some View {
            let traits = StillTraits(scale: scale, scheme: scheme, typeSize: typeSize).chart
            let sizing = StillSizing { proposal in host.size(proposal, traits: traits) }
            return sizing {
                GeometryReader { geometry in
                    EngineDrawingView(
                        drawing: EngineDrawing(host.figure(in: geometry.size, traits: traits), size: geometry.size)
                    )
                }
            }
        }
    }

    /// As big as `size` says for what it's offered, its content placed in that.
    struct StillSizing: Layout {
        var size: (ProposedViewSize) -> CGSize?

        init(_ size: @escaping (ProposedViewSize) -> CGSize?) { self.size = size }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            size(proposal) ?? proposal.replacingUnspecifiedDimensions()
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for subview in subviews { subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
        }
    }

    #if canImport(UIKit) && !os(watchOS)
        /// A piece's figure in layers, laid out again as its size, its light or dark or the reader's text size changes.
        final class EngineFigureView<Host: EngineFigureHost>: UIView {
            var host: Host {
                didSet { setNeedsLayout() }
            }

            init(host: Host) {
                self.host = host
                super.init(frame: .zero)
                isUserInteractionEnabled = false
                accessibilityElementsHidden = true
                registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]) {
                    (view: EngineFigureView, _: UITraitCollection) in view.setNeedsLayout()
                }
            }

            required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

            override func layoutSubviews() {
                super.layoutSubviews()
                for sublayer in layer.sublayers ?? [] { sublayer.removeFromSuperlayer() }
                let scale = traitCollection.displayScale
                for element in host.figure(in: bounds.size, traits: ChartTraits(collection: traitCollection)).elements {
                    layer.addSublayer(Self.layer(element, scale: scale))
                }
            }

            private static func layer(_ element: EngineFigure.Element, scale: CGFloat) -> CALayer {
                switch element {
                case .shape(let path, let fill, let evenOdd, let stroke, let style):
                    let shape = CAShapeLayer()
                    shape.contentsScale = scale
                    shape.path = path
                    (shape.fillColor, shape.strokeColor, shape.lineWidth) = (fill, stroke, style.lineWidth)
                    shape.fillRule = evenOdd ? .evenOdd : .nonZero
                    shape.lineCap = style.lineCap == .round ? .round : style.lineCap == .square ? .square : .butt
                    shape.lineJoin = style.lineJoin == .round ? .round : style.lineJoin == .bevel ? .bevel : .miter
                    shape.lineDashPattern = style.dash.isEmpty ? nil : style.dash.map { NSNumber(value: Double($0)) }
                    shape.lineDashPhase = style.dashPhase
                    return shape
                case .rect(let rect, let color):
                    let layer = CALayer()
                    (layer.backgroundColor, layer.frame) = (color, rect)
                    return layer
                case .words(let string, let font, let color, let frame, let truncates):
                    let text = CATextLayer()
                    text.string = string
                    text.font = font
                    text.fontSize = font.pointSize
                    text.foregroundColor = color
                    text.contentsScale = scale
                    if truncates { text.truncationMode = .end }
                    text.frame = frame
                    return text
                case .gradient(let colors, let locations, let start, let end, let frame):
                    let gradient = CAGradientLayer()
                    gradient.frame = frame
                    (gradient.startPoint, gradient.endPoint) = (start, end)
                    gradient.colors = colors
                    gradient.locations = locations.map { NSNumber(value: $0) }
                    return gradient
                }
            }
        }

        /// A piece's layers in SwiftUI's layout, as big as it says for what it's offered.
        private struct EngineFigureRepresented<Host: EngineFigureHost>: UIViewRepresentable {
            var host: Host

            func makeUIView(context: Context) -> EngineFigureView<Host> { EngineFigureView(host: host) }

            func updateUIView(_ view: EngineFigureView<Host>, context: Context) {
                view.host = host
            }

            func sizeThatFits(
                _ proposal: ProposedViewSize,
                uiView view: EngineFigureView<Host>,
                context: Context
            )
                -> CGSize?
            {
                host.size(proposal, traits: ChartTraits(collection: view.traitCollection))
            }
        }
    #endif
#endif
