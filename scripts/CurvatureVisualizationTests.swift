import Foundation
import simd

@main
struct CurvatureVisualizationTests {
    static func main() {
        testSphereSignAndScale()
        testTorusSignChange()
        testMappings()
        print("Curvature visualization tests passed")
    }

    private static func testSphereSignAndScale() {
        let unit = octahedron(radius: 1)
        let double = octahedron(radius: 2)
        let unitField = requireField(unit)
        let doubleField = requireField(double)

        require(unitField.gaussian.allSatisfy { $0 > 0 }, "sphere Gaussian curvature must be positive")
        require(unitField.mean.allSatisfy { $0 > 0 }, "sphere mean curvature must be positive")

        let gaussianRatio = average(unitField.gaussian) / average(doubleField.gaussian)
        let meanRatio = average(unitField.mean) / average(doubleField.mean)
        require(abs(gaussianRatio - 4) < 0.001, "Gaussian curvature must scale as 1/r²")
        require(abs(meanRatio - 2) < 0.001, "mean curvature must scale as 1/r")
    }

    private static func testTorusSignChange() {
        let torus = torusMesh(majorRadius: 1, minorRadius: 0.32, majorSegments: 72, minorSegments: 32)
        let field = requireField(torus)
        let outer = field.gaussian[0]
        let inner = field.gaussian[16]
        let transition = field.gaussian[8]

        require(outer > 0, "outer torus must have positive Gaussian curvature")
        require(inner < 0, "inner torus must have negative Gaussian curvature")
        require(abs(transition) < max(abs(outer), abs(inner)) * 0.12, "torus transition must be near zero")
    }

    private static func testMappings() {
        let linear = CurvatureMapping.make(
            values: [-2, 0, 2],
            scaleMode: .linear,
            rangeMode: .fixed,
            fixedMaximum: 2
        )
        require(abs(linear.textureCoordinates[0].x - 0) < 1e-6, "negative maximum must map to purple endpoint")
        require(abs(linear.textureCoordinates[1].x - 0.5) < 1e-6, "zero must map to chartreuse midpoint")
        require(abs(linear.textureCoordinates[2].x - 1) < 1e-6, "positive maximum must map to red endpoint")

        let nonlinear = CurvatureMapping.make(
            values: [-100, -1, 0, 1, 100],
            scaleMode: .signedAsinh,
            rangeMode: .fixed,
            fixedMaximum: 100
        )
        require(nonlinear.textureCoordinates[1].x < 0.5, "negative asinh values must remain negative")
        require(nonlinear.textureCoordinates[3].x > 0.5, "positive asinh values must remain positive")
        require(abs(nonlinear.textureCoordinates[2].x - 0.5) < 1e-6, "asinh must preserve zero")
    }

    private typealias Mesh = (
        positions: [SIMD3<Float>],
        normals: [SIMD3<Float>],
        indices: [UInt32]
    )

    private static func requireField(_ mesh: Mesh) -> MeshCurvatureField {
        guard let field = MeshCurvatureField.calculate(
            positions: mesh.positions,
            normals: mesh.normals,
            indices: mesh.indices
        ) else {
            fatalError("curvature calculation returned nil")
        }
        return field
    }

    private static func octahedron(radius: Float) -> Mesh {
        let positions: [SIMD3<Float>] = [
            SIMD3(0, 0, radius), SIMD3(0, 0, -radius),
            SIMD3(radius, 0, 0), SIMD3(0, radius, 0),
            SIMD3(-radius, 0, 0), SIMD3(0, -radius, 0)
        ]
        let normals = positions.map(simd_normalize)
        let indices: [UInt32] = [
            0, 2, 3, 0, 3, 4, 0, 4, 5, 0, 5, 2,
            1, 3, 2, 1, 4, 3, 1, 5, 4, 1, 2, 5
        ]
        return (positions, normals, indices)
    }

    private static func torusMesh(
        majorRadius: Float,
        minorRadius: Float,
        majorSegments: Int,
        minorSegments: Int
    ) -> Mesh {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        positions.reserveCapacity(majorSegments * minorSegments)
        normals.reserveCapacity(majorSegments * minorSegments)

        for majorIndex in 0..<majorSegments {
            let u = Float(majorIndex) * 2 * .pi / Float(majorSegments)
            for minorIndex in 0..<minorSegments {
                let v = Float(minorIndex) * 2 * .pi / Float(minorSegments)
                let cv = cos(v)
                let sv = sin(v)
                let cu = cos(u)
                let su = sin(u)
                let radial = majorRadius + minorRadius * cv
                positions.append(SIMD3(radial * cu, minorRadius * sv, radial * su))
                normals.append(SIMD3(cv * cu, sv, cv * su))
            }
        }

        var indices: [UInt32] = []
        indices.reserveCapacity(majorSegments * minorSegments * 6)
        for majorIndex in 0..<majorSegments {
            let nextMajor = (majorIndex + 1) % majorSegments
            for minorIndex in 0..<minorSegments {
                let nextMinor = (minorIndex + 1) % minorSegments
                let a = UInt32(majorIndex * minorSegments + minorIndex)
                let b = UInt32(nextMajor * minorSegments + minorIndex)
                let c = UInt32(nextMajor * minorSegments + nextMinor)
                let d = UInt32(majorIndex * minorSegments + nextMinor)
                indices.append(contentsOf: [a, d, c, a, c, b])
            }
        }
        return (positions, normals, indices)
    }

    private static func average(_ values: [Float]) -> Float {
        values.reduce(0, +) / Float(values.count)
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() {
            fatalError(message)
        }
    }
}
