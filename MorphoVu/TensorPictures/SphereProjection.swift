import DiffLangSwiftCore
import DiffLangSymEngineAdapter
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

/// How a map changes lengths at one point: the largest and smallest stretch.
nonisolated struct Stretch: Hashable, Sendable {
    let largest, smallest: Double

    var area: Double { largest * smallest }
    /// 1 for a circle, larger the flatter the ellipse.
    var flattening: Double { largest / smallest }

    /// The images `u`, `v` of two orthonormal tangent vectors determine the pullback
    /// metric [[u·u, u·v], [u·v, v·v]]. The stretches are the roots of its eigenvalues.
    init(_ u: SIMD3<Double>, _ v: SIMD3<Double>) {
        let mean = (simd_dot(u, u) + simd_dot(v, v)) / 2
        let half = (simd_dot(u, u) - simd_dot(v, v)) / 2
        let spread = (half * half + simd_dot(u, v) * simd_dot(u, v)).squareRoot()
        largest = (mean + spread).squareRoot()
        smallest = max(0, mean - spread).squareRoot()
    }
}

/// A projection with its exact derivative, ready to evaluate.
nonisolated struct SphereProjectionMap: Sendable {
    enum Failure: Error { case notThreeCoordinates }

    /// A tangent frame of the sphere and what the map makes of it.
    struct Frame: Sendable {
        var point: SIMD3<Double>
        /// Image of the unit vector pointing away from the point of contact.
        var outward: SIMD3<Double>
        /// Image of the unit vector along the parallel.
        var around: SIMD3<Double>

        var stretch: Stretch { Stretch(outward, around) }
    }

    let projection: SphereProjection
    private let kernel: ScalarKernel

    /// Symbolic differentiation stays on the main actor: see `FormulaSolid.init`.
    @MainActor
    init(_ projection: SphereProjection) throws {
        self.projection = projection
        let statements = try GeometryProgramParser().parse(projection.formula).statements
        guard statements.count == 1, case .expression(let node) = statements[0].form,
              case .application(SemanticSymbols.list, let components) = node, components.count == 3 else {
            throw Failure.notThreeCoordinates
        }
        let differentiator = SymEngineDifferentiator()
        let partials = try ["x", "y", "z"].flatMap { variable in
            try components.map { try differentiator.derivative(of: $0, withRespectTo: variable) }
        }
        kernel = try ScalarKernel(outputs: components + partials, parameters: ["x", "y", "z", "a"])
    }

    /// `angle` is measured at the sphere's center from the point of contact, `longitude`
    /// around the axis. Nil at the opposite pole, which has no image.
    func frame(angle: Double, longitude: Double, curving a: Double) -> Frame? {
        let (s, c) = (sin(angle), cos(angle)), (sl, cl) = (sin(longitude), cos(longitude))
        guard let v = kernel.evaluate([s * cl, s * sl, -c, a]) else { return nil }
        func push(_ t: SIMD3<Double>) -> SIMD3<Double> {
            t.x * SIMD3(v[3], v[4], v[5]) + t.y * SIMD3(v[6], v[7], v[8]) + t.z * SIMD3(v[9], v[10], v[11])
        }
        return Frame(point: SIMD3(v[0], v[1], v[2]),
                     outward: push(SIMD3(c * cl, c * sl, s)),
                     around: push(SIMD3(-sl, cl, 0)))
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
    static let circleRadius = 0.1
    /// The probe moves along the meridian that faces the viewer.
    static let probeLongitude = -Double.pi / 2

    private static let gridColor = SpatialDiagram.Color(red: 0.62, green: 0.74, blue: 0.90)
    private static let sheetColor = SpatialDiagram.Color(red: 0.30, green: 0.52, blue: 0.85, opacity: 0.22)
    private static let roundColor = SpatialDiagram.Color(red: 0.10, green: 0.78, blue: 0.68)
    private static let flatColor = SpatialDiagram.Color(red: 1.0, green: 0.45, blue: 0.10)
    private static let probeColor = SpatialDiagram.Color(red: 1.0, green: 0.84, blue: 0.25)
    private static let arrowColor = SpatialDiagram.Color(red: 0.95, green: 0.25, blue: 0.45)

    static func diagram(of map: SphereProjectionMap, curving a: Double, probeAngle: Double) -> SpatialDiagram {
        var diagram = SpatialDiagram()
        addSheet(map, a, to: &diagram)
        addGrid(map, a, to: &diagram)
        addCircles(map, a, to: &diagram)
        addProbe(map, a, probeAngle, to: &diagram)
        return diagram
    }

    private static func addSheet(_ map: SphereProjectionMap, _ a: Double, to diagram: inout SpatialDiagram) {
        let rings = 24, sectors = 72
        var sheet = SpatialDiagram.Surface(positions: [], normals: [], indices: [], color: sheetColor)
        for ring in 0...rings {
            for sector in 0...sectors {
                guard let frame = map.frame(angle: extent * Double(ring) / Double(rings),
                                            longitude: 2 * .pi * Double(sector) / Double(sectors),
                                            curving: a) else { return }
                sheet.positions.append(SIMD3(frame.point))
                sheet.normals.append(SIMD3(simd_normalize(simd_cross(frame.outward, frame.around))))
            }
        }
        let stride = UInt32(sectors + 1)
        for ring in 0..<UInt32(rings) {
            for sector in 0..<UInt32(sectors) {
                let i = ring * stride + sector
                sheet.indices += [i, i + stride, i + stride + 1, i, i + stride + 1, i + 1]
            }
        }
        diagram.surfaces.append(sheet)
    }

    private static func addGrid(_ map: SphereProjectionMap, _ a: Double, to diagram: inout SpatialDiagram) {
        func curve(_ count: Int, _ position: (Double) -> (angle: Double, longitude: Double)) {
            let points = (0...count).compactMap { step -> SIMD3<Float>? in
                let (angle, longitude) = position(Double(step) / Double(count))
                return map.frame(angle: angle, longitude: longitude, curving: a).map { SIMD3($0.point) }
            }
            diagram.curves.append(.init(points: points, radius: 0.008, color: gridColor))
        }
        for step in 1...8 {
            curve(72) { (extent * Double(step) / 8, 2 * .pi * $0) }
        }
        for step in 0..<24 {
            curve(20) { (extent * $0, 2 * .pi * Double(step) / 24) }
        }
    }

    private static func addCircles(_ map: SphereProjectionMap, _ a: Double, to diagram: inout SpatialDiagram) {
        for ring in 0...3 {
            for sector in 0..<(ring == 0 ? 1 : 12) {
                guard let frame = map.frame(angle: Double(ring) * .pi / 6, longitude: Double(sector) * .pi / 6,
                                            curving: a) else { continue }
                // Fully orange at a ratio of 2 to 1.
                let flatness = min(1, max(0, log2(frame.stretch.flattening)))
                diagram.surfaces.append(disc(frame, color: roundColor.mixed(with: flatColor, Float(flatness))))
            }
        }
    }

    private static func addProbe(_ map: SphereProjectionMap, _ a: Double, _ angle: Double,
                                 to diagram: inout SpatialDiagram) {
        guard let frame = map.frame(angle: angle, longitude: probeLongitude, curving: a) else { return }
        let edge = (0...48).map { step in
            SIMD3<Float>(rim(frame, 2 * .pi * Double(step) / 48))
        }
        diagram.curves.append(.init(points: edge, radius: 0.014, color: probeColor))
        // Raised to the inner side so the arrows are not buried in the disc.
        let normal = simd_normalize(simd_cross(frame.around, frame.outward))
        for vector in [frame.outward, frame.around] {
            let tail = frame.point + 0.015 * normal
            let tip = tail + 2.5 * circleRadius * vector
            diagram.arrows.append(.init(tail: SIMD3(tail), tip: SIMD3(tip), radius: 0.012, color: arrowColor))
            diagram.labels.append(.init(text: String(format: "×%.2f", simd_length(vector)),
                                        position: SIMD3(tip + 0.09 * simd_normalize(vector) + 0.06 * normal),
                                        size: 0.11, color: arrowColor))
        }
    }

    /// The image of the circle of radius `circleRadius` in the tangent plane. It is an
    /// ellipse, drawn in the tangent plane of the image.
    private static func rim(_ frame: SphereProjectionMap.Frame, _ t: Double) -> SIMD3<Double> {
        frame.point + circleRadius * (cos(t) * frame.outward + sin(t) * frame.around)
    }

    private static func disc(_ frame: SphereProjectionMap.Frame, color: SpatialDiagram.Color) -> SpatialDiagram.Surface {
        let sides = 40
        let normal = SIMD3<Float>(simd_normalize(simd_cross(frame.outward, frame.around)))
        return .init(
            positions: [SIMD3(frame.point)] + (0..<sides).map {
                SIMD3(rim(frame, 2 * .pi * Double($0) / Double(sides)))
            },
            normals: Array(repeating: normal, count: sides + 1),
            indices: (0..<UInt32(sides)).flatMap { [0, $0 + 1, ($0 + 1) % UInt32(sides) + 1] },
            color: color)
    }
}
