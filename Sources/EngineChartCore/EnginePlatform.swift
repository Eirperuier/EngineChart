#if canImport(SwiftUI)
    package import CoreGraphics
    import SwiftUI
    #if canImport(UIKit)
        import UIKit
    #else
        import AppKit
    #endif
    #if !os(watchOS)
        import QuartzCore
    #endif

    // The engine draws a chart wherever a card is drawn: on iOS on screen in a view of its own (`EngineChartView`),
    // and anywhere (iOS, macOS, watchOS) as paths and words (`PlotScene`, `EngineDrawing`). What it draws with comes in
    // each platform's own types.

    #if canImport(UIKit)
        typealias ChartColor = UIColor
        typealias ChartFont = UIFont
    #else
        typealias ChartColor = NSColor
        typealias ChartFont = NSFont
    #endif

    /// Where a chart is drawn: how finely, and what its colors are there (light or dark, and on iOS all the traits that
    /// pick a system color: contrast, level).
    struct ChartTraits {
        #if canImport(UIKit) && !os(watchOS)
            var collection: UITraitCollection
            var scale: CGFloat { collection.displayScale }
            func resolve(_ color: UIColor) -> CGColor { color.resolvedColor(with: collection).cgColor }
            /// `body` with colors resolving as they do here.
            func asCurrent(_ body: () -> Void) { collection.performAsCurrent(body) }
        #elseif os(macOS)
            var scale: CGFloat
            var appearance: NSAppearance
            func resolve(_ color: NSColor) -> CGColor {
                var resolved = color.cgColor
                appearance.performAsCurrentDrawingAppearance { resolved = color.cgColor }
                return resolved
            }
            func asCurrent(_ body: () -> Void) { appearance.performAsCurrentDrawingAppearance(body) }
        #else
            var scale: CGFloat
            func resolve(_ color: UIColor) -> CGColor { color.cgColor }
            func asCurrent(_ body: () -> Void) { body() }
        #endif
    }

    extension ChartTraits {
        /// A text style's font, as the reader's size makes it here.
        func font(_ style: ChartFont.TextStyle) -> ChartFont {
            #if canImport(UIKit) && !os(watchOS)
                UIFont.preferredFont(forTextStyle: style, compatibleWith: collection)
            #else
                ChartFont.preferredFont(forTextStyle: style)
            #endif
        }
    }

    extension ChartColor {
        /// The platform's colors Swift Charts draws its own axes in, and the background inside a hollow point.
        #if canImport(UIKit) && !os(watchOS)
            static var chartLine: ChartColor { .tertiaryLabel }
            static var chartLabel: ChartColor { .secondaryLabel }
            static var chartBackground: ChartColor { .systemBackground }
        #elseif os(macOS)
            static var chartLine: ChartColor { .tertiaryLabelColor }
            static var chartLabel: ChartColor { .secondaryLabelColor }
            static var chartBackground: ChartColor { .textBackgroundColor }
        #else
            // watchOS is always dark: iOS's dark label colors, on black.
            static var chartLine: ChartColor { UIColor(red: 235 / 255, green: 235 / 255, blue: 245 / 255, alpha: 0.3) }
            static var chartLabel: ChartColor { UIColor(red: 235 / 255, green: 235 / 255, blue: 245 / 255, alpha: 0.6) }
            static var chartBackground: ChartColor { .black }
        #endif

        /// This color, as it is where it's drawn, a `share` as opaque.
        func fading(to share: Double) -> ChartColor {
            #if canImport(UIKit) && !os(watchOS)
                UIColor { traits in
                    let resolved = self.resolvedColor(with: traits)
                    return resolved.withAlphaComponent(resolved.cgColor.alpha * share)
                }
            #elseif os(macOS)
                NSColor(name: nil) { appearance in
                    var faded = self
                    appearance.performAsCurrentDrawingAppearance {
                        let resolved = self.cgColor
                        faded = NSColor(cgColor: resolved.copy(alpha: resolved.alpha * share) ?? resolved) ?? self
                    }
                    return faded
                }
            #else
                withAlphaComponent(cgColor.alpha * share)
            #endif
        }
    }

    #if os(macOS)
        extension NSFont {
            /// A line's height, as UIKit's fonts give it.
            var lineHeight: CGFloat { ascender - descender + leading }
        }
    #endif

    /// The longest each step of the engine's chart has taken on the main thread, by name, for the
    /// frame monitor to write beside the frames.
    @MainActor package enum Lab {
        package static var slowest: [String: Double] = [:]
        package static var counts: [String: Int] = [:]
        /// When things happened, for lining up late frames: seconds since the monitor started, and what.
        package static var marks: [[String: Any]] = []
        package static var began: CFTimeInterval = 0
        /// The time now, as the frame monitor's display link reads it.
        package static var now: CFTimeInterval {
            #if os(watchOS)
                ProcessInfo.processInfo.systemUptime
            #else
                CACurrentMediaTime()
            #endif
        }

        package static func mark(_ what: String) {
            guard began > 0 else { return }  // only while a frame monitor measures
            marks.append(["t": ((now - began) * 100).rounded() / 100, "what": what])
        }

        package static func started() -> CFTimeInterval { now }

        package static func note(_ step: String, since start: CFTimeInterval) {
            let ms = (now - start) * 1000
            slowest[step] = max(slowest[step] ?? 0, ms)
            counts[step, default: 0] += 1
        }
    }
#endif
