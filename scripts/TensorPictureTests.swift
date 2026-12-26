@testable import MorphoVu
import Foundation
import simd

/// Checks that each map preserves what it promises at every stage.
@main
@MainActor
struct TensorPictureTests {
    static func main() throws {
        let conformal = try SphereProjectionMap(.stereographic)
        let equalArea = try SphereProjectionMap(.equalArea)
        for a in [1, 0.8, 0.5, 0.1, 1e-6, 0] {
            for degrees in stride(from: 0.0, through: 120, by: 7.5) {
                for longitude in [0, 0.7, 2.9, -1.4] {
                    let angle = degrees * .pi / 180
                    let c = conformal.frame(angle: angle, longitude: longitude, curving: a)!
                    require(close(c.stretch.flattening, 1), "stereographic projection must keep circles round")
                    let e = equalArea.frame(angle: angle, longitude: longitude, curving: a)!
                    require(close(e.stretch.area, 1), "the equal-area projection must keep areas")
                    for frame in [c, e] {
                        // On the sphere of radius 1/a that touches z = 0: |p|² a = 2 z.
                        require(abs(simd_length_squared(frame.point) * a - 2 * frame.point.z) < 1e-9,
                                "the image must lie on the growing sphere")
                    }
                    if a == 1 {
                        let p = SIMD3(sin(angle) * cos(longitude), sin(angle) * sin(longitude), 1 - cos(angle))
                        require(simd_distance(c.point, p) < 1e-12 && simd_distance(e.point, p) < 1e-12,
                                "both must start as the unit sphere")
                        require(close(c.stretch.largest, 1) && close(e.stretch.largest, 1), "and stretch nothing")
                    }
                    if a == 0 {
                        require(close(simd_length(c.point), 2 * tan(angle / 2)), "stereographic radius 2 tan(θ/2)")
                        require(close(simd_length(e.point), 2 * sin(angle / 2)), "equal-area radius 2 sin(θ/2)")
                        require(close(c.stretch.largest, 1 / pow(cos(angle / 2), 2)), "stretch 1/cos²(θ/2)")
                        require(close(e.stretch.largest, 1 / cos(angle / 2)), "stretch 1/cos(θ/2)")
                    }
                }
            }
        }
        // The derivative must be the derivative of the map, not merely have its properties.
        for map in [conformal, equalArea] {
            let h = 1e-5, at = { map.frame(angle: 1 + $0, longitude: 0.4, curving: 0.3)!.point }
            let estimate = (at(h) - at(-h)) / (2 * h)
            require(simd_distance(estimate, map.frame(angle: 1, longitude: 0.4, curving: 0.3)!.u) < 1e-8,
                    "the derivative must match a difference quotient")
        }
        require(conformal.frame(angle: .pi, longitude: 0, curving: 0) == nil, "the far pole has no image")

        for map in [conformal, equalArea] {
            try testMeshes(map.projection.title, surfaces: 38, curves: 33) {
                SphereProjectionPicture.diagram(of: map, curving: 1 - $0, probeAngle: 1)
            }
        }
        try testInversion()
        print("Tensor picture tests passed")
    }

    private static func testInversion() throws {
        let map = try TorusInversionMap()
        let strengths = [0, 1e-6, 0.1, 0.2, TorusInversionMap.greatestStrength]
        for b in strengths {
            for i in 0..<24 {
                let angle = Double(i) * .pi / 12
                for j in 0..<24 {
                    let ring = Double(j) * .pi / 12
                    let start = map.frame(tube: angle, ring: ring, strength: 0)!
                    let frame = map.frame(tube: angle, ring: ring, strength: b)!
                    require(close(frame.stretch.flattening, 1), "inversion must keep circles round")
                    // Against the definition of an inversion, computed without the formula.
                    if b >= 0.1 {
                        let center = SIMD3(-1 / b, 0, 0), away = start.point - center
                        var expected = center + simd_length_squared(center) / simd_length_squared(away) * away
                        expected.x.negate()
                        require(simd_distance(frame.point, expected) < 1e-9, "must be a mirrored inversion")
                    }
                    if b == 0 {
                        let p = frame.point, d = (p.x * p.x + p.y * p.y).squareRoot() - 1
                        require(close(d * d + p.z * p.z, 0.16) && close(frame.stretch.largest, 1), "must start as the torus")
                    }
                    let outward = frame.point + 1e-3 * frame.normal
                    require(!isInside(outward, b) && isInside(frame.point - 1e-3 * frame.normal, b),
                            "the normal must point out of the solid")
                }
                requireCircle((0..<24).map { map.frame(tube: angle, ring: Double($0) * .pi / 12, strength: b)!.point })
                requireCircle((0..<24).map { map.frame(tube: Double($0) * .pi / 12, ring: angle, strength: b)!.point })
            }
        }
        let h = 1e-5, at = { map.frame(tube: 1 + $0, ring: 2.5, strength: 0.3)!.point }
        // The tangent vector has unit length and the tube has radius 0.4.
        let estimate = (at(h) - at(-h)) / (2 * h * TorusInversionMap.tubeRadius)
        require(simd_distance(estimate, map.frame(tube: 1, ring: 2.5, strength: 0.3)!.u) < 1e-7,
                "the derivative must match a difference quotient")

        for step in 0...10 {
            let diagram = map.diagram(strength: Double(step) / 10 * TorusInversionMap.greatestStrength, markedAngle: 2)
            for p in diagram.surfaces.flatMap(\.positions) {
                require(p.z > ProjectionExample.torusInversion.bottom, "must stay above the floor")
                require(simd_length(p) < ProjectionExample.torusInversion.reach, "must fit in the volume")
            }
        }
        try testMeshes("Inversion", surfaces: 73, curves: 37) {
            map.diagram(strength: $0 * TorusInversionMap.greatestStrength, markedAngle: 2)
        }
    }

    /// Goes back to the torus: the inverse map is the same one with -b.
    private static func isInside(_ p: SIMD3<Double>, _ b: Double) -> Bool {
        let square = simd_length_squared(p)
        let q = (p - SIMD3(b * square, 0, 0)) / (1 - 2 * b * p.x + b * b * square)
        let d = (q.x * q.x + q.y * q.y).squareRoot() - TorusInversionMap.ringRadius
        return d * d + q.z * q.z < TorusInversionMap.tubeRadius * TorusInversionMap.tubeRadius
    }

    private static func requireCircle(_ points: [SIMD3<Double>]) {
        // The center of the circle through three of the points.
        let a = points[0], u = points[8] - a, v = points[16] - a, n = simd_cross(u, v)
        let center = a + (simd_length_squared(u) * simd_cross(v, n) + simd_length_squared(v) * simd_cross(n, u))
            / (2 * simd_length_squared(n))
        for p in points {
            require(abs(simd_distance(p, center) - simd_distance(a, center)) < 1e-9
                    && abs(simd_dot(p - a, simd_normalize(n))) < 1e-9, "the grid must stay made of circles")
        }
    }

    /// `diagram` takes the progress from 0 to 1.
    private static func testMeshes(_ name: String, surfaces: Int, curves: Int,
                                   _ diagram: (Double) -> SpatialDiagram) throws {
        for progress in [0, 0.5, 1] {
            let diagram = diagram(progress)
            require(diagram.surfaces.count == surfaces && diagram.curves.count == curves, "sheet, circles, grid, mark")
            require(diagram.arrows.count == 2 && diagram.labels.count == 2, "two stretches with labels")
            var mesh = DiagramMesh()
            diagram.surfaces.forEach { mesh.add($0) }
            diagram.curves.forEach { mesh.add($0) }
            diagram.arrows.forEach { mesh.add($0) }
            require(mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "finite positions")
            require(mesh.normals.allSatisfy { abs(simd_length($0) - 1) < 1e-3 }, "unit normals")
            // Each triangle must face the way its normals point, or it is invisible.
            for i in stride(from: 0, to: mesh.indices.count, by: 3) {
                let (p, q, r) = (Int(mesh.indices[i]), Int(mesh.indices[i + 1]), Int(mesh.indices[i + 2]))
                let facing = simd_cross(mesh.positions[q] - mesh.positions[p], mesh.positions[r] - mesh.positions[p])
                let normal = mesh.normals[p] + mesh.normals[q] + mesh.normals[r]
                require(simd_dot(facing, normal) > -1e-7, "triangles must face outward")
            }
        }
        let entity = SpatialDiagramEntity(), clock = ContinuousClock()
        var worst = Duration.zero, total = Duration.zero
        for step in 0..<60 {
            let time = try clock.measure { try entity.show(diagram(Double(step) / 60)) }
            worst = max(worst, time); total += time
        }
        print("\(name): \(total / 60) per frame on average, \(worst) at worst (unoptimized build)")
    }

    private static func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 * max(1, abs(b)) }

    private static func require(_ condition: Bool, _ message: String) {
        guard condition else { fatalError(message) }
    }
}
