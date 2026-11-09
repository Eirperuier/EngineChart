#if canImport(SwiftUI)
    import SwiftUI

    /// Something a chart draws, as Swift Charts writes it: a mark (`BarMark`), marks written together, marks written
    /// once for each of several things (`for day in days { … }`), each with its modifiers.
    public protocol ChartContent {
        /// The marks it writes where it stands in the chart, each as the engine's writing (`ChartNode`).
        func chartNodes(in place: ChartPlace) -> [ChartNode]
    }

    /// Where content stands in a chart: which of what's written it is (the same for each thing a loop writes it for)
    /// and which of those things. Marks written once in a loop are drawn as one plot, as Swift Charts draws a `ForEach`'s.
    public struct ChartPlace: Hashable, Sendable {
        var path: [Int] = []
        var elements: [ChartValue] = []

        public init() {}

        func at(_ index: Int) -> ChartPlace {
            var place = self
            place.path.append(index)
            return place
        }

        func element(_ value: ChartValue) -> ChartPlace {
            var place = self
            place.elements.append(value)
            return place
        }

        /// A node's id here.
        var id: ChartNodeID { ChartNodeID(written: AnyHashable(path), elements: elements) }
    }

    /// Writes a chart's content as Swift Charts' builder does: marks in order, `for` loops, `if` and `switch`.
    @resultBuilder public enum ChartContentBuilder {
        public static func buildBlock() -> ChartGroup { ChartGroup(parts: []) }
        public static func buildBlock(_ parts: any ChartContent...) -> ChartGroup { ChartGroup(parts: parts) }
        public static func buildArray(_ parts: [any ChartContent]) -> ChartLoop { ChartLoop(parts: parts) }
        public static func buildOptional(_ part: (any ChartContent)?) -> ChartGroup { ChartGroup(parts: part.map { [$0] } ?? []) }
        public static func buildEither(first part: any ChartContent) -> ChartBranch { ChartBranch(branch: 0, part: part) }
        public static func buildEither(second part: any ChartContent) -> ChartBranch { ChartBranch(branch: 1, part: part) }
        public static func buildLimitedAvailability(_ part: any ChartContent) -> ChartGroup { ChartGroup(parts: [part]) }
    }

    /// Content written one after another, each in its own place.
    public struct ChartGroup: ChartContent {
        let parts: [any ChartContent]

        public func chartNodes(in place: ChartPlace) -> [ChartNode] {
            parts.enumerated().flatMap { index, part in part.chartNodes(in: place.at(index)) }
        }
    }

    /// Content written once for each of several things (`for`): each the same mark, for its own thing.
    public struct ChartLoop: ChartContent {
        let parts: [any ChartContent]

        public func chartNodes(in place: ChartPlace) -> [ChartNode] {
            parts.enumerated().flatMap { index, part in part.chartNodes(in: place.element(.number(Double(index)))) }
        }
    }

    /// One of an `if`'s or a `switch`'s ways, each its own place.
    public struct ChartBranch: ChartContent {
        let branch: Int
        let part: any ChartContent

        public func chartNodes(in place: ChartPlace) -> [ChartNode] { part.chartNodes(in: place.at(branch)) }
    }

    /// Content for each of a collection's elements, told apart by `id`: `Chart(days) { day in … }` writes this.
    public struct ChartForEach<Data: RandomAccessCollection, ID: Hashable>: ChartContent {
        let data: Data
        let id: KeyPath<Data.Element, ID>
        let content: (Data.Element) -> any ChartContent

        public func chartNodes(in place: ChartPlace) -> [ChartNode] {
            data.flatMap { element in
                content(element).chartNodes(in: place.element(.string(String(describing: element[keyPath: id]))))
            }
        }
    }

    /// Content with a modifier on each of its marks, as written after it.
    public struct ModifiedChartContent<Content: ChartContent>: ChartContent {
        let content: Content
        let modifier: (ChartPlace) -> ChartModifier

        public func chartNodes(in place: ChartPlace) -> [ChartNode] {
            let modifier = modifier(place)
            return content.chartNodes(in: place).map { node in
                var node = node
                node.modifiers.append(modifier)
                return node
            }
        }
    }

    extension ChartContent {
        /// This content with the modifier `name` on each of its marks.
        func modified(_ name: String, _ arguments: [String: ChartValue?] = [:]) -> ModifiedChartContent<Self> {
            let written = arguments.compactMapValues { $0 }
            return ModifiedChartContent(content: self) { _ in ChartModifier(name: name, arguments: written) }
        }

        func modified(_ make: @escaping (ChartPlace) -> ChartModifier) -> ModifiedChartContent<Self> {
            ModifiedChartContent(content: self, modifier: make)
        }
    }

    /// A key no other closure has: views, marks and functions written in Swift are told apart by where they were made.
    enum ChartKeys {
        nonisolated(unsafe) private static var count = 0

        static func next() -> AnyHashable {
            count += 1
            return AnyHashable("·swift \(count)")
        }
    }
#endif
