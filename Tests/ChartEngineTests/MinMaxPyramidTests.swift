import Testing

@testable import ChartEngine

@Suite struct MinMaxPyramidTests {
    /// Uneven x, so columns hold different numbers of points.
    func series(_ count: Int) -> SeriesColumns {
        var state: UInt64 = 7
        var x = 0.0
        var xs: [Double] = []
        var ys: [Double] = []
        for _ in 0..<count {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            x += Double(state >> 60) + 0.5
            xs.append(x)
            ys.append(Double(state >> 40 % 1000) / 7)
        }
        return SeriesColumns(x: xs, y: ys)
    }

    /// Every point of the stretch, put in its column one by one.
    func plain(_ series: SeriesColumns, from start: Double, to end: Double, count: Int) -> [ColumnSpan?] {
        var result = [ColumnSpan?](repeating: nil, count: count)
        let width = (end - start) / Double(count)
        for index in series.x.indices where series.x[index] >= start && series.x[index] < end {
            let column = min(Int((series.x[index] - start) / width), count - 1)
            let span = ColumnSpan(series.x[index], series.y[index])
            if result[column] == nil { result[column] = span } else { result[column]!.add(span) }
        }
        return result
    }

    /// Runs read from the coarser levels land whole in one column; where a run
    /// would straddle two, the level is fine enough that its points share one.
    @Test(arguments: [(10_000, 100), (10_000, 1083), (100_000, 361), (3, 10), (1, 1)])
    func columnsAreThePointsInThem(count: Int, columns: Int) {
        let series = series(count)
        let pyramid = MinMaxPyramid(series)
        let start = series.x[count / 7]
        let end = series.x[count - 1 - count / 9] + 0.25
        let thinned = pyramid.columns(from: start, to: end, count: columns)
        let exact = plain(series, from: start, to: end, count: columns)
        let lows = zip(thinned, exact).map { ($0?.low, $1?.low) }
        #expect(lows.allSatisfy { $0.0 == $0.1 })
        let highs = zip(thinned, exact).map { ($0?.high, $1?.high) }
        #expect(highs.allSatisfy { $0.0 == $0.1 })
        #expect(thinned.compactMap { $0 }.count == exact.compactMap { $0 }.count)
    }
}

@Suite struct PyramidTotalTests {
    @Test func aStretchsTotalIsItsValuesAdded() {
        let series = SeriesColumns(x: [0, 1, 2, 3, 4, 5], y: [1, 2, 3, 4, 5, 6])
        let pyramid = MinMaxPyramid(series)
        #expect(pyramid.total(from: 1, to: 4) == (9, 3))
        #expect(pyramid.total(from: -10, to: 10) == (21, 6))
        #expect(pyramid.total(from: 4.5, to: 4.6) == (0, 0))
    }
}
