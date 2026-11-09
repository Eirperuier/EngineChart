#if canImport(SwiftUI)
    import SwiftUI
    #if canImport(UIKit)
        import UIKit
    #else
        import AppKit
    #endif

    // A card drawn into an image (`cardDrawsIntoImage`: ImageRenderer), by WidgetKit, or off iOS can't hold the
    // engine's UIKit views: a chart is laid out there without its view, as its view lays it out (`PlotScene`), and its
    // other pieces (a legend, a pie, shades) are worked out as figures (`EngineFigure`), all drawn as SwiftUI draws paths
    // and words (`EngineDrawing`). What the card wrote over a chart (annotations, overlays, a plot style) stays SwiftUI
    // over it, where the chart says its marks stand.

    /// The traits SwiftUI draws with where a view's drawing is shown: its scale, light or dark, the reader's text size.
    struct StillTraits: Equatable {
        var scale: CGFloat
        var scheme: ColorScheme
        var typeSize: DynamicTypeSize

        /// Where a chart's drawn with them.
        var chart: ChartTraits {
            #if canImport(UIKit) && !os(watchOS)
                ChartTraits(
                    collection: UITraitCollection { traits in
                        traits.displayScale = scale
                        traits.userInterfaceStyle = scheme == .dark ? .dark : .light
                        traits.preferredContentSizeCategory = UIContentSizeCategory(typeSize)
                    }
                )
            #elseif os(macOS)
                ChartTraits(
                    scale: scale,
                    appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua) ?? .currentDrawing()
                )
            #else
                ChartTraits(scale: scale)
            #endif
        }
    }
#endif
