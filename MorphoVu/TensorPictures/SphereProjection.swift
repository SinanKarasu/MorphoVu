import Foundation
import simd

/// A map of the unit sphere to the plane, together with every shape in between.
///
/// Instead of moving points along straight lines, the sphere grows. At `curving` a = 1
/// it is the unit sphere; for smaller a the image is part of a sphere of radius 1/a; at
/// a = 0 it is the plane. All of them touch the plane z = 0 at the same point, the image
/// of (0, 0, -1). What each map preserves, it therefore preserves at every moment.
enum SphereProjection: String, CaseIterable, Identifiable, Sendable {
    case stereographic, equalArea

    nonisolated var id: Self { self }

    nonisolated var title: String {
        switch self {
        case .stereographic: "Stereographic"
        case .equalArea: "Equal-area"
        }
    }

    nonisolated var summary: String {
        switch self {
        case .stereographic: "Keeps angles. Circles stay circles, but they grow."
        case .equalArea: "Keeps areas. Circles flatten into ellipses of the same area."
        }
    }

    /// The map in DiffLang, for a point (x, y, z) of the unit sphere.
    nonisolated var formula: String {
        switch self {
        case .stereographic:
            """
            [2*x/((1 - z) + a^2*(1 + z)), 2*y/((1 - z) + a^2*(1 + z)), \
            2*a*(1 + z)/((1 - z) + a^2*(1 + z))]
            """
        case .equalArea:
            """
            [x*sqrt((2 - a^2*(1 + z))/(1 - z)), y*sqrt((2 - a^2*(1 + z))/(1 - z)), a*(1 + z)]
            """
        }
    }
}

/// A projection, ready to evaluate.
nonisolated struct SphereProjectionMap: Sendable {
    let projection: SphereProjection
    private let map: SpaceMap

    @MainActor
    init(_ projection: SphereProjection) throws {
        self.projection = projection
        map = try SpaceMap(projection.formula, parameter: "a")
    }

    /// `angle` is measured at the sphere's center from the point of contact, `longitude`
    /// around the axis. In the frame, u points away from the point of contact and v along
    /// the parallel. Nil at the opposite pole, which has no image.
    func frame(angle: Double, longitude: Double, curving a: Double) -> TangentFrame? {
        let (s, c) = (sin(angle), cos(angle)), (sl, cl) = (sin(longitude), cos(longitude))
        return map.carry(TangentFrame(point: SIMD3(s * cl, s * sl, -c),
                                      u: SIMD3(c * cl, c * sl, s),
                                      v: SIMD3(-sl, cl, 0)), parameter: a)
    }
}

/// Draws a projection: the grid, small circles carried by the derivative, and one
/// circle singled out with its two stretches.
nonisolated struct SphereProjectionPicture {
    /// The region shown reaches this far from the point of contact. The rest of the
    /// sphere is left out because its image goes to infinity.
    static let extent = 120.0 * .pi / 180
    /// Radius of the largest image, that of the stereographic projection at `extent`.
    static let largestRadius = 2 * tan(extent / 2)
    /// The probe moves along the meridian that faces the viewer.
    static let probeLongitude = -Double.pi / 2

    static func diagram(of map: SphereProjectionMap, curving a: Double, probeAngle: Double) -> SpatialDiagram {
        var diagram = SpatialDiagram()
        addSheet(map, a, to: &diagram)
        addGrid(map, a, to: &diagram)
        addCircles(map, a, to: &diagram)
        if let frame = map.frame(angle: probeAngle, longitude: probeLongitude, curving: a) {
            diagram.addMarkedCircle(frame)
        }
        return diagram
    }

    private static func addSheet(_ map: SphereProjectionMap, _ a: Double, to diagram: inout SpatialDiagram) {
        diagram.addSheet(rows: 24, columns: 72) {
            map.frame(angle: extent * $0, longitude: 2 * .pi * $1, curving: a)
        }
    }

    private static func addGrid(_ map: SphereProjectionMap, _ a: Double, to diagram: inout SpatialDiagram) {
        for step in 1...8 {
            diagram.addGridLine(segments: 72) {
                map.frame(angle: extent * Double(step) / 8, longitude: 2 * .pi * $0, curving: a)
            }
        }
        for step in 0..<24 {
            diagram.addGridLine(segments: 20) {
                map.frame(angle: extent * $0, longitude: 2 * .pi * Double(step) / 24, curving: a)
            }
        }
    }

    private static func addCircles(_ map: SphereProjectionMap, _ a: Double, to diagram: inout SpatialDiagram) {
        for ring in 0...3 {
            for sector in 0..<(ring == 0 ? 1 : 12) {
                guard let frame = map.frame(angle: Double(ring) * .pi / 6, longitude: Double(sector) * .pi / 6,
                                            curving: a) else { continue }
                diagram.addCircle(frame)
            }
        }
    }
}
