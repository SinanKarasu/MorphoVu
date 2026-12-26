import Foundation
import simd

/// A torus turning into a Dupin cyclide by inversion.
///
/// At `strength` b the map is the inversion in the sphere that has its center at
/// (-1/b, 0, 0) and passes through the origin, followed by the mirror x -> -x. The mirror
/// makes b = 0, where the center is infinitely far away, the identity. So every shape
/// on the way is a true inversion of the torus: angles are kept, and circles stay
/// circles, at every moment.
nonisolated struct TorusInversionMap: Sendable {
    /// Distance from the axis to the middle of the tube, and radius of the tube.
    static let ringRadius = 1.0, tubeRadius = 0.4
    /// The center stops at a distance of 2.86. At 1.4 it would touch the torus, whose
    /// image would then reach infinity.
    static let greatestStrength = 0.35

    static let formula = """
        [(x + b*(x^2 + y^2 + z^2))/(1 + 2*b*x + b^2*(x^2 + y^2 + z^2)), \
        y/(1 + 2*b*x + b^2*(x^2 + y^2 + z^2)), \
        z/(1 + 2*b*x + b^2*(x^2 + y^2 + z^2))]
        """

    private let map: SpaceMap

    @MainActor
    init() throws { map = try SpaceMap(Self.formula, parameter: "b") }

    /// `tube` is the angle around the tube, 0 on the outside and a quarter turn on top;
    /// `ring` is the angle around the axis. In the frame, u points around the tube and v
    /// along the ring.
    func frame(tube: Double, ring: Double, strength b: Double) -> TangentFrame? {
        let (s, c) = (sin(tube), cos(tube)), (sr, cr) = (sin(ring), cos(ring))
        let distance = Self.ringRadius + Self.tubeRadius * c
        return map.carry(TangentFrame(point: SIMD3(distance * cr, distance * sr, Self.tubeRadius * s),
                                      u: SIMD3(-s * cr, -s * sr, c),
                                      v: SIMD3(-sr, cr, 0)), parameter: b)
    }

    /// The marked circle goes along the front of the ring, from the side that shrinks
    /// (0) to the side that grows (half a turn).
    func markedFrame(along angle: Double, strength: Double) -> TangentFrame? {
        frame(tube: .pi / 3, ring: -angle, strength: strength)
    }

    func diagram(strength: Double, markedAngle: Double) -> SpatialDiagram {
        var diagram = SpatialDiagram()
        diagram.addSheet(rows: 32, columns: 72) {
            frame(tube: 2 * .pi * $0, ring: 2 * .pi * $1, strength: strength)
        }
        for step in 0..<12 {
            diagram.addGridLine(segments: 72) {
                frame(tube: 2 * .pi * Double(step) / 12, ring: 2 * .pi * $0, strength: strength)
            }
        }
        for step in 0..<24 {
            diagram.addGridLine(segments: 32) {
                frame(tube: 2 * .pi * $0, ring: 2 * .pi * Double(step) / 24, strength: strength)
            }
        }
        for tube in 0..<6 {
            for ring in 0..<12 {
                if let frame = frame(tube: Double(tube) * .pi / 3, ring: Double(ring) * .pi / 6, strength: strength) {
                    diagram.addCircle(frame)
                }
            }
        }
        if let frame = markedFrame(along: markedAngle, strength: strength) { diagram.addMarkedCircle(frame) }
        return diagram
    }
}
