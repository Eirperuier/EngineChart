import Foundation

/// A series as two columns of numbers, x ascending: a date is its seconds
/// since 1970, a category its index. What every mark of a series reads, kept
/// apart from the card's values so a million points are two arrays, not a
/// million nodes (docs/chart-engine.md §5).
public struct SeriesColumns: Sendable {
    public let x: [Double]
    public let y: [Double]

    public init(x: [Double], y: [Double]) {
        precondition(x.count == y.count, "a series has as many x as y")
        self.x = x
        self.y = y
    }

    public var count: Int { x.count }

    /// The first index whose x is at least `value`.
    public func lowerBound(_ value: Double) -> Int {
        var low = 0
        var high = x.count
        while low < high {
            let middle = (low + high) / 2
            if x[middle] < value { low = middle + 1 } else { high = middle }
        }
        return low
    }
}

/// What falls in one pixel column of a series: its first and last values, as
/// a line enters and leaves the column, and its lowest and highest, so a
/// spike thinner than a pixel still shows. Four values a column draw a line
/// that looks the same as all of its points (the M4 reduction).
public struct ColumnSpan: Sendable, Equatable {
    public var first: Double
    public var last: Double
    public var low: Double
    public var high: Double
    /// The x of its first and last points, where the line meets the
    /// neighbouring columns.
    public var firstX: Double
    public var lastX: Double

    init(_ x: Double, _ y: Double) {
        first = y
        last = y
        low = y
        high = y
        firstX = x
        lastX = x
    }

    mutating func add(_ other: ColumnSpan) {
        last = other.last
        lastX = other.lastX
        low = min(low, other.low)
        high = max(high, other.high)
    }
}

/// A series summed up at every power of two: level k holds a span for each
/// run of 2^k points. Reading a stretch at a width takes the coarsest level
/// whose runs still fit a pixel, so drawing costs about the pixels it fills,
/// however many points are behind them.
public struct MinMaxPyramid: Sendable {
    public let series: SeriesColumns
    /// Level 0 is the points themselves (not kept); levels[k - 1] is level k.
    let levels: [[ColumnSpan]]
    /// The sum of the values before each index, and of them all at the end: any stretch's total in two
    /// lookups, for a summary of what's shown (an average, a total) as it scrolls.
    let prefix: [Double]

    public init(_ series: SeriesColumns) {
        self.series = series
        var running = 0.0
        var prefix = [0.0]
        prefix.reserveCapacity(series.count + 1)
        for value in series.y {
            running += value
            prefix.append(running)
        }
        self.prefix = prefix
        var levels: [[ColumnSpan]] = []
        var below = (0..<series.count).map { ColumnSpan(series.x[$0], series.y[$0]) }
        while below.count > 1 {
            var level: [ColumnSpan] = []
            level.reserveCapacity((below.count + 1) / 2)
            var index = 0
            while index < below.count {
                var span = below[index]
                if index + 1 < below.count { span.add(below[index + 1]) }
                level.append(span)
                index += 2
            }
            levels.append(level)
            below = level
        }
        self.levels = levels
    }

    /// The total of the values whose x is from `start` up to `end`, and how many there are.
    public func total(from start: Double, to end: Double) -> (sum: Double, count: Int) {
        let first = series.lowerBound(start)
        let past = max(series.lowerBound(end), first)
        return (prefix[past] - prefix[first], past - first)
    }

    /// The series across `columns` pixel columns from `start` to `end`: a span
    /// for each column with points in it, nil for an empty one.
    public func columns(from start: Double, to end: Double, count columns: Int) -> [ColumnSpan?] {
        var result = [ColumnSpan?](repeating: nil, count: max(columns, 0))
        guard columns > 0, end > start, series.count > 0 else { return result }
        let first = series.lowerBound(start)
        let past = series.lowerBound(end)
        guard first < past else { return result }
        // Runs of 2^level points, at most half a column each: most fall in one column.
        let perColumn = Double(past - first) / Double(columns)
        let level = perColumn < 4 ? 0 : min(Int(log2(perColumn)) - 1, levels.count)
        let width = (end - start) / Double(columns)
        func column(_ x: Double) -> Int { min(max(Int((x - start) / width), 0), columns - 1) }
        func put(_ span: ColumnSpan) {
            let at = column(span.firstX)
            if result[at] == nil { result[at] = span } else { result[at]!.add(span) }
        }
        func point(_ index: Int) { put(ColumnSpan(series.x[index], series.y[index])) }
        // A run in one column goes in whole; one across a column's edge, as its halves.
        func run(_ level: Int, _ index: Int) {
            if level == 0 { return point(index) }
            let span = levels[level - 1][index]
            if column(span.firstX) == column(span.lastX) { return put(span) }
            run(level - 1, index * 2)
            if (index * 2 + 1) << (level - 1) < series.count { run(level - 1, index * 2 + 1) }
        }
        let size = 1 << level
        // Whole runs inside the stretch, the points at its ragged ends one by one.
        let firstRun = (first + size - 1) / size
        let pastRun = past / size
        if level == 0 || firstRun >= pastRun {
            for index in first..<past { point(index) }
        } else {
            for index in first..<firstRun * size { point(index) }
            for index in firstRun..<pastRun { run(level, index) }
            for index in pastRun * size..<past { point(index) }
        }
        return result
    }
}
