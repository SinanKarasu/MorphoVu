@testable import MorphoVu
import Foundation
import ManifoldKit

@main
struct CurvatureVisualizationTests {
    static func main() {
        testMappings()
        testRegularSurfaceFiltering()
        print("Curvature mapping tests passed")
    }

    private static func testRegularSurfaceFiltering() {
        let sharpFiltered = CurvatureMapping.preparedValues(
            values: [-100, 1, 1],
            maxDihedralAngles: [75, 0, 0],
            surfaceMode: .regular,
            sharpAngle: 45,
            rejectsOutliers: false
        )
        require(sharpFiltered == [0, 1, 1], "sharp samples must become neutral")

        let values = Array(repeating: Float(1), count: 50) + [100]
        let outlierFiltered = CurvatureMapping.preparedValues(
            values: values,
            maxDihedralAngles: [],
            surfaceMode: .regular,
            sharpAngle: 45,
            rejectsOutliers: true
        )
        require(outlierFiltered.last == 0, "an isolated statistical outlier must become neutral")

        // A unit sphere's patch seams differ from the rest by about 1%.
        let sphere = Solid.sphere(radius: 1, segments: 96).meshData(includingCurvature: true, curvatureRefinement: 1)!
        let sphereFiltered = CurvatureMapping.preparedValues(
            values: sphere.gaussianCurvature,
            maxDihedralAngles: sphere.maxDihedralAngles,
            surfaceMode: .regular,
            sharpAngle: 115,
            rejectsOutliers: true
        )
        require(sphereFiltered == sphere.gaussianCurvature, "a sphere's seams must not be rejected")

        // The filter must still catch a spike on that nearly uniform surface.
        let spiked = CurvatureMapping.preparedValues(
            values: sphere.gaussianCurvature + [50],
            maxDihedralAngles: [],
            surfaceMode: .regular,
            sharpAngle: 115,
            rejectsOutliers: true
        )
        require(spiked.last == 0 && spiked.dropLast().allSatisfy { $0 != 0 }, "only the spike must be rejected")

        let raw = CurvatureMapping.preparedValues(
            values: [-100, 1, 1],
            maxDihedralAngles: [75, 0, 0],
            surfaceMode: .rawMesh,
            sharpAngle: 45,
            rejectsOutliers: true
        )
        require(raw == [-100, 1, 1], "raw mode must preserve every native sample")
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

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() {
            fatalError(message)
        }
    }
}
