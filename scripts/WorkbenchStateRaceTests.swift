@testable import MorphoVu
import Foundation

@main
@MainActor
struct WorkbenchStateRaceTests {
    static func main() async {
        let state = MorphoWorkbenchState()
        require(state.curvatureRefinement == .off, "refinement must stay off until it preserves curvature")

        // Deliberately start a relatively expensive build before the final,
        // cheap selection. A stale result must never replace the cube.
        state.selectedPreset = .torus
        state.selectedPreset = .cube

        let deadline = ContinuousClock.now + .seconds(5)
        while state.isBuilding && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        require(!state.isBuilding, "cube build timed out")
        requireCube(state)

        // Give the abandoned sphere and torus work time to complete. Their
        // results must still be ignored by the generation check.
        try? await Task.sleep(for: .milliseconds(500))
        requireCube(state)

        state.selectedPreset = .sphere
        state.meshResolution = .low
        state.curvatureRefinement = .off
        await waitForBuild(state, description: "low-resolution source mesh")

        let lowSourceVertices = state.solid.vertexCount
        require(
            state.meshData?.vertexCount == lowSourceVertices,
            "refinement-off analysis must preserve the source vertex count"
        )

        state.meshResolution = .high
        state.curvatureRefinement = .anticipatory
        await waitForBuild(state, description: "anticipatory high-resolution mesh")

        require(
            state.solid.vertexCount > lowSourceVertices,
            "higher source resolution must produce more vertices"
        )
        require(
            (state.meshData?.vertexCount ?? 0) > state.solid.vertexCount,
            "anticipatory refinement must increase the analyzed vertex count"
        )

        print("Workbench preset race and mesh control tests passed")
    }

    private static func waitForBuild(
        _ state: MorphoWorkbenchState,
        description: String
    ) async {
        let deadline = ContinuousClock.now + .seconds(5)
        while state.isBuilding && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        require(!state.isBuilding, "\(description) build timed out")
    }

    private static func requireCube(_ state: MorphoWorkbenchState) {
        require(state.selectedPreset == .cube, "selected preset changed unexpectedly")
        require(state.solid.vertexCount == 8, "a stale build replaced the cube solid")
        require(state.solid.triangleCount == 12, "a stale build replaced the cube mesh")
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() {
            fatalError(message)
        }
    }
}
