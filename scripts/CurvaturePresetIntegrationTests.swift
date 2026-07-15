@testable import MorphoVu
import Foundation
import ManifoldKit

@main
struct CurvaturePresetIntegrationTests {
    static func main() {
        let sphere = field(for: .sphere)
        require(sphere.gaussian.allSatisfy { $0.isFinite && $0 > 0 }, "sphere must be positively curved")

        let torus = field(for: .torus)
        guard let minimum = torus.gaussian.min(), let maximum = torus.gaussian.max() else {
            fatalError("torus curvature was empty")
        }
        require(minimum < 0, "torus must contain negative Gaussian curvature")
        require(maximum > 0, "torus must contain positive Gaussian curvature")

        let cylinder = field(for: .cylinder)
        let regularCylinder = regularValues(from: cylinder, quantity: .gaussian)
        require(
            regularCylinder.filter { abs($0) > 0.05 }.isEmpty,
            "regularized cylinder Gaussian curvature must be zero away from its rims"
        )

        let twins = field(for: .twinSpheres)
        let regularTwins = regularValues(from: twins, quantity: .gaussian).filter { $0 != 0 }
        require(!regularTwins.isEmpty, "twin spheres must retain regular surface samples")
        let expectedTwinCurvature: Float = 1 / (0.8 * 0.8)
        let averageTwinCurvature = regularTwins.reduce(0, +) / Float(regularTwins.count)
        require(
            abs(averageTwinCurvature - expectedTwinCurvature) < 0.15,
            "regularized twin sphere curvature must match 1/r²"
        )

        print("Curvature preset integration tests passed")
        print("Sphere Gaussian range: \(range(of: sphere.gaussian))")
        print("Torus Gaussian range: \(range(of: torus.gaussian))")
    }

    private static func field(for preset: MorphoPreset) -> MeshCurvatureField {
        guard let mesh = preset.makeSolid().meshData(
                  includingCurvature: true,
                  curvatureRefinement: 3
              ),
              let field = MeshCurvatureField(mesh: mesh) else {
            fatalError("could not calculate curvature for \(preset.title)")
        }
        require(field.gaussian.count == mesh.vertexCount, "curvature and vertex counts must match")
        return field
    }

    private static func regularValues(
        from field: MeshCurvatureField,
        quantity: CurvatureQuantity
    ) -> [Float] {
        CurvatureMapping.preparedValues(
            values: field.values(for: quantity),
            maxDihedralAngles: field.maxDihedralAngles,
            surfaceMode: .regular,
            sharpAngle: 45,
            rejectsOutliers: true
        )
    }

    private static func range(of values: [Float]) -> String {
        String(format: "%.4g ... %.4g", values.min() ?? 0, values.max() ?? 0)
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() {
            fatalError(message)
        }
    }
}
