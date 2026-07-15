@testable import MorphoVu
import Foundation

@main
@MainActor
struct WorkbenchStateRaceTests {
    static func main() async {
        let state = MorphoWorkbenchState()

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

        print("Workbench preset race tests passed")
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
