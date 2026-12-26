@testable import MorphoVu
import Foundation
import simd

/// Checks that each projection preserves what it promises at every stage of unrolling.
@main
@MainActor
struct SphereProjectionTests {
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
            require(simd_distance(estimate, map.frame(angle: 1, longitude: 0.4, curving: 0.3)!.outward) < 1e-8,
                    "the derivative must match a difference quotient")
        }
        require(conformal.frame(angle: .pi, longitude: 0, curving: 0) == nil, "the far pole has no image")

        try testMeshes(conformal, equalArea)
        print("Sphere projection tests passed")
    }

    private static func testMeshes(_ maps: SphereProjectionMap...) throws {
        let entity = SpatialDiagramEntity()
        let clock = ContinuousClock()
        for map in maps {
            for a in [1, 0.5, 0] {
                let diagram = SphereProjectionPicture.diagram(of: map, curving: a, probeAngle: 1)
                require(diagram.surfaces.count == 38 && diagram.curves.count == 33, "sheet, circles, grid and probe")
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
            var worst = Duration.zero, total = Duration.zero
            for step in 0..<60 {
                let time = try clock.measure {
                    try entity.show(SphereProjectionPicture.diagram(of: map, curving: Double(step) / 60, probeAngle: 1))
                }
                worst = max(worst, time); total += time
            }
            print("\(map.projection.title): \(total / 60) per frame on average, \(worst) at worst (unoptimized build)")
        }
    }

    private static func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 * max(1, abs(b)) }

    private static func require(_ condition: Bool, _ message: String) {
        guard condition else { fatalError(message) }
    }
}
