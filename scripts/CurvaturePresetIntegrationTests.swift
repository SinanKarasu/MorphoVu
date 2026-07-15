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

        print("Curvature preset integration tests passed")
        print("Sphere Gaussian range: \(range(of: sphere.gaussian))")
        print("Torus Gaussian range: \(range(of: torus.gaussian))")
    }

    private static func field(for preset: MorphoPreset) -> MeshCurvatureField {
        guard let mesh = preset.makeSolid().meshData(),
              let field = MeshCurvatureField.calculate(
                positions: mesh.positions,
                normals: mesh.normals,
                indices: mesh.indices
              ) else {
            fatalError("could not calculate curvature for \(preset.title)")
        }
        require(field.gaussian.count == mesh.vertexCount, "curvature and vertex counts must match")
        return field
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
