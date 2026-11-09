import CoreGraphics
import Testing

@testable import ChartEngine

@Suite struct SectorsTests {
    /// Shares of the turn from twelve o'clock clockwise, in order; nothing takes no share.
    @Test func slices() {
        let slices = Sectors.slices([1, 3, 0])
        #expect(abs(slices[0].start + .pi / 2) < 1e-9)
        #expect(abs(slices[0].end - 0) < 1e-9)
        #expect(abs(slices[1].end - 3 * .pi / 2) < 1e-9)
        #expect(slices[2].start == slices[2].end)
    }

    /// The outer radius is of the room, the inner of the outer (as Swift Charts measures them).
    @Test func radii() {
        #expect(Sectors.radii(outer: .automatic, inner: .ratio(0.6), room: 50) == (50, 30))
        #expect(Sectors.radii(outer: .inset(10), inner: .ratio(0.5), room: 67) == (57, 28.5))
        #expect(Sectors.radii(outer: .fixed(60), inner: .fixed(30), room: 100) == (60, 30))
    }

    /// A quarter from twelve to three o'clock stays in that quarter, inside its radius; kept apart and
    /// rounded it shrinks inside its plain shape; the whole turn is a ring.
    @Test func paths() {
        let center = CGPoint(x: 100, y: 100)
        let quarter = Sectors.Slice(start: -.pi / 2, end: 0)
        let plain = Sectors.path(quarter, center: center, outer: 50, inner: 20).boundingBoxOfPath
        #expect(abs(plain.minX - 100) < 1e-6 && abs(plain.maxY - 100) < 1e-6)
        #expect(abs(plain.maxX - 150) < 1e-6 && abs(plain.minY - 50) < 1e-6)
        let kept = Sectors.path(quarter, center: center, outer: 50, inner: 20, inset: 4, cornerRadius: 4).boundingBoxOfPath
        #expect(kept.minX >= 102 - 1e-6 && kept.maxY <= 98 + 1e-6 && kept.maxX < 150 && kept.minY > 50)
        let ring = Sectors.path(Sectors.Slice(start: -.pi / 2, end: 3 * .pi / 2), center: center, outer: 50, inner: 20)
        #expect(ring.contains(CGPoint(x: 140, y: 100), using: .evenOdd))
        #expect(!ring.contains(CGPoint(x: 110, y: 100), using: .evenOdd))
    }
}
