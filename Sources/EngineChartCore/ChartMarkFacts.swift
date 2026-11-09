#if canImport(SwiftUI)
    import ChartEngine
    import Foundation

    /// What a chart reads off its marks, worked out once for each array of them. A chart's body asks its marks for
    /// their names, categories, annotations, legend and shades each time it's drawn, a walk over every mark each
    /// (iOS 27 simulator: 1.1 s for 100,000 points opening a chart, five walks of them); the same marks are the same
    /// array until the card changes them, so each walk is kept for it.
    ///
    /// An array is known by its storage, held while it's kept, so the same address can't be another array's: a card
    /// that changes its marks makes another array.
    enum ChartMarkFacts {
        private struct Entry {
            var marks: [ChartNode]
            var facts: [String: Fact]
        }

        /// A fact as made, nil too (an optional cast from a dictionary's missing value would read as a nil fact).
        private struct Fact {
            var value: Any
        }

        private static let lock = NSLock()
        nonisolated(unsafe) private static var entries: [Entry] = []
        /// The charts' marks kept: those of the charts on screen, a few at a time.
        private static let kept = 8

        /// `make` for `marks`, as worked out before for the same array under `key`.
        static func fact<Value>(_ marks: [ChartNode], _ key: String, _ make: () -> Value) -> Value {
            let storage = Self.storage(marks)
            if let fact = lock.withLock({ entries.first { Self.storage($0.marks) == storage }?.facts[key] }),
                let known = fact.value as? Value
            {
                return known
            }
            // Outside the lock: a fact can be made of others.
            let made = make()
            lock.withLock {
                if let index = entries.firstIndex(where: { Self.storage($0.marks) == storage }) {
                    var entry = entries.remove(at: index)
                    entry.facts[key] = Fact(value: made)
                    entries.insert(entry, at: 0)
                } else {
                    entries.insert(Entry(marks: marks, facts: [key: Fact(value: made)]), at: 0)
                    if entries.count > kept { entries.removeLast(entries.count - kept) }
                }
            }
            return made
        }

        /// What a chart reads off every one of its marks, gathered in one walk (`ChartMarkSurvey`).
        @MainActor static func survey(_ marks: [ChartNode]) -> ChartMarkSurvey {
            fact(marks, "survey") { ChartMarkSurvey(marks) }
        }

        /// A chart's marks as each is drawn: a Group among them (`Group { … }`, a ForEach's modifiers, a use of the card's
        /// own chart content, `extension ChartContent`'s or a `struct …: ChartContent`) gives way to the marks it holds,
        /// each taking the group's modifiers it doesn't write itself, a nearer group's before a farther one's, as Swift
        /// Charts' marks take a ForEach's (macOS 27, measured: a ForEach's `.foregroundStyle(.red)` over a mark's own
        /// `.blue` leaves that one blue, the others red). The marks as they are where none is a Group.
        static func drawn(_ marks: [ChartNode]) -> [ChartNode] {
            fact(marks, "drawn") {
                func holds(_ nodes: [ChartNode]) -> Bool {
                    nodes.contains { $0.component == group || $0.content.values.contains(where: holds) }
                }
                return holds(marks) ? flattened(marks, handed: []) : marks
            }
        }

        private static let group = "Group"

        private static func flattened(_ nodes: [ChartNode], handed: [ChartModifier]) -> [ChartNode] {
            var marks: [ChartNode] = []
            for node in nodes {
                if node.component == group {
                    let own = Set(node.modifiers.map(\.name))
                    let handing = node.modifiers + handed.filter { !own.contains($0.name) }
                    for children in node.content.values { marks += flattened(children, handed: handing) }
                    continue
                }
                var mark = node
                if !handed.isEmpty {
                    let own = Set(node.modifiers.map(\.name))
                    mark.modifiers += handed.filter { !own.contains($0.name) }
                }
                mark.content = node.content.mapValues { flattened($0, handed: handed) }
                marks.append(mark)
            }
            return marks
        }

        private static func storage(_ marks: [ChartNode]) -> UnsafeRawPointer? {
            marks.withUnsafeBufferPointer { UnsafeRawPointer($0.baseAddress) }
        }
    }

    /// What a chart reads off every one of its marks, in one walk over them, each in the order the marks first come:
    /// the names along x and down y; the series `foregroundStyle(by:)` names, the values `lineStyle(by:)`, `symbol(by:)`
    /// and `symbolSize(by:)` name and the most and least `symbolSize(by:)` sizes by; each series' first mark with a shape;
    /// the least and most number marks are styled by, where all styled by a value are by a number; whether any mark
    /// is a sector, whether any has an annotation, and whether any's symbol is a view (`.symbol { … }`).
    struct ChartMarkSurvey {
        var xNames: [String] = []
        var yNames: [String] = []
        var series: [String] = []
        var dashed: [String] = []
        var shaped: [String] = []
        var sizeNames: [String] = []
        var sizeMost = 0.0
        var sizeLeast = Double.infinity
        /// A series' first mark with a shape: the value it's shaped by and the values shaped by by then, or the shape it
        /// names.
        var symbols: [(name: String, value: String?, named: PointSymbol?, seen: [String])] = []
        var levels: (Double, Double)?
        var sectors = false
        var annotated = false
        var symbolViews = false

        @MainActor init(_ marks: [ChartNode]) {
            var (xSeen, ySeen, seriesSeen, symbolNamed) = (Set<String>(), Set<String>(), Set<String>(), Set<String>())
            var (low, high, numbered) = (Double.infinity, -Double.infinity, true)
            func walk(_ nodes: [ChartNode]) {
                for node in nodes {
                    if let name = ChartView.category(node, "x"), xSeen.insert(name).inserted { xNames.append(name) }
                    if let name = ChartView.category(node, "y"), ySeen.insert(name).inserted { yNames.append(name) }
                    if node.component == "SectorMark" { sectors = true }
                    if !annotated, node.modifiers.contains(where: { $0.name == "annotation" }) { annotated = true }
                    if !symbolViews, node.modifiers.contains(where: EngineChart.isSymbolView) { symbolViews = true }
                    // Styled by a value: a number, or no scale of shades.
                    if numbered, let by = EngineShades.by(node) {
                        if case .number(let number) = by {
                            (low, high) = (min(low, number), max(high, number))
                        } else {
                            numbered = false
                        }
                    }
                    if node.component.hasSuffix("Mark") { survey(node, &seriesSeen, &symbolNamed) }
                    for children in node.content.values { walk(children) }
                }
            }
            walk(marks)
            levels = numbered && low <= high ? (low, high) : nil
        }

        /// A mark's series, the values its styles are by, and its shape.
        @MainActor private mutating func survey(
            _ node: ChartNode,
            _ seriesSeen: inout Set<String>,
            _ symbolNamed: inout Set<String>
        ) {
            let style = node.modifiers.first { $0.name == "foregroundStyle" }
            if case .symbol(let by)? = style?.arguments["by"], let name = ChartValues.string(by.arguments["value"]),
                seriesSeen.insert(name).inserted
            {
                series.append(name)
            }
            if let value = EngineChart.by(node.modifiers.last { $0.name == "lineStyle" }), !dashed.contains(value) {
                dashed.append(value)
            }
            let symbol = node.modifiers.last { $0.name == "symbol" }
            let shapedBy = EngineChart.by(symbol)
            if let shapedBy, !shaped.contains(shapedBy) { shaped.append(shapedBy) }
            switch EngineChart.sized(node.modifiers.last { $0.name == "symbolSize" }) {
            case .name(let name)?: if !sizeNames.contains(name) { sizeNames.append(name) }
            case .number(let number)?: (sizeMost, sizeLeast) = (max(sizeMost, number), min(sizeLeast, number))
            case nil: break
            }
            guard let symbol else { return }
            var named: PointSymbol?
            // An outlined one (`strokeBorder`) is Swift Charts' circle there (iOS 27, measured).
            if shapedBy == nil, case .symbol(let shape)? = symbol.arguments["symbol"] {
                named = PointSymbol(rawValue: shape.name)
            }
            if shapedBy != nil || named != nil, let name = EngineChart.by(style), symbolNamed.insert(name).inserted {
                symbols.append((name, shapedBy, named, shaped))
            }
        }
    }
#endif
