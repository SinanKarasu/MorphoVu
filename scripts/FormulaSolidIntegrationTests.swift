@testable import MorphoVu
import Foundation
import ManifoldKit

/// Runs formulas through SymEngine, the Swift kernel, Manifold and the Workbench
/// state, and compares volumes with closed forms.
@main
@MainActor
struct FormulaSolidIntegrationTests {
    static func main() async throws {
        // A plate: width × depth × thickness, exactly.
        try requireVolume("0", ("-1", "1"), ("0", "3"), "0.5", expected: 3, tolerance: 1e-5)

        // A tube wall, joined around u: 2π r h L.
        let tube = try requireVolume("[cos(u), sin(u), v]", ("0", "2*pi"), ("0", "1"), "0.1",
                                     expected: 0.2 * .pi, tolerance: 2e-3)
        // Joined, 96 columns × 97 rows × 2 sheets; a seam would add a column.
        require(tube.vertexCount == 96 * 97 * 2, "the tube must join where u meets itself")

        // A closed torus shell: area 4π²Rr times thickness, as total curvature is 0.
        let torus = "[(0.8 + 0.3*cos(v))*cos(u), (0.8 + 0.3*cos(v))*sin(u), 0.3*sin(v)]"
        let shell = try requireVolume(torus, ("0", "2*pi"), ("0", "2*pi"), "0.06",
                                      expected: 4 * .pi * .pi * 0.8 * 0.3 * 0.06, tolerance: 3e-3)
        require((shell - .cube(size: SIMD3(4, 4, 0.1))).isValid, "a formula solid must support booleans")

        // Reversing a parameter flips the normal; the solid must not turn inside out.
        try requireVolume("[u, -v, 0]", ("0", "1"), ("0", "1"), "0.2", expected: 0.2, tolerance: 1e-6)

        for example in MapExample.allCases {
            let solid = try FormulaSolid(MapEditorState(example).input()).makeSolid(segments: 96)
            require(solid.isValid && solid.volume > 0, "\(example.title) must be a solid")
        }

        requireFailure("sqrt(x)", ("0", "1"), ("0", "1"), "0.1") { // infinite slope at x = 0
            if case FormulaSolidError.undefined = $0 { true } else { false }
        }
        requireFailure("[sin(v)*cos(u), sin(v)*sin(u), cos(v)]", ("0", "2*pi"), ("0", "pi"), "0.1") { // poles
            if case FormulaSolidError.singular = $0 { true } else { false }
        }
        requireFailure("[cos(u), sin(u), v]", ("0", "pi"), ("0", "1"), "3") { // folds past the axis
            if case FormulaSolidError.tooThick = $0 { true } else { false }
        }
        requireFailure("x", ("1", "1"), ("0", "1"), "0.1") { $0 as? FormulaSolidError == .emptyRange }
        requireFailure("x", ("0", "1"), ("0", "1"), "-1") { $0 as? FormulaSolidError == .invalidThickness }
        requireFailure("x", ("0", "one"), ("0", "1"), "1") { $0 as? FormulaSolidError == .notANumber("one") }
        requireFailure("x + q", ("0", "1"), ("0", "1"), "0.1") { "\($0)".contains("q") }

        // A unit sphere has Gaussian and mean curvature 1.
        guard let mesh = Solid.sphere(radius: 1, segments: 64).meshData(includingCurvature: true, curvatureRefinement: 1),
              let field = MeshCurvatureField(mesh: mesh) else { fatalError("the sphere has no curvature") }
        for values in [field.gaussian, field.mean] {
            let average = values.reduce(0, +) / Float(values.count)
            print("unit sphere: average curvature \(average)")
            require(abs(average - 1) < 0.03, "a unit sphere must have curvature 1")
        }

        await testWorkbenchState()
        print("Formula solid integration tests passed")
    }

    private static func testWorkbenchState() async {
        let state = MorphoWorkbenchState()
        let saddle = try! MapEditorState(.saddle).input()
        state.build(saddle)
        await finish(state)
        require(state.builtFormula == saddle && state.lastError == nil, "the saddle must be built")
        require(state.curvatureField != nil, "a formula solid must have a curvature field")
        require(state.contractText.contains("x^2 - y^2"), "the contract must name the formula")
        let volume = state.solid.volume

        // A failed formula keeps the last good solid and its description.
        state.build(try! FormulaSolidInput(formula: "1/x", first: ("-1", "1"), second: ("0", "1"), thickness: "0.1"))
        await finish(state)
        require(state.lastError != nil, "an undefined formula must report an error")
        require(state.solid.volume == volume && state.builtFormula == saddle, "the previous solid must remain")

        // A preset chosen during a formula build wins.
        state.build(try! MapEditorState(.torus).input())
        state.selectedPreset = .cube
        await finish(state)
        try? await Task.sleep(for: .seconds(1))
        require(state.solid.vertexCount == 8 && state.builtFormula == nil, "a stale formula replaced the cube")
        require(state.lastError == nil, "an old error must clear")
    }

    private static func finish(_ state: MorphoWorkbenchState) async {
        let deadline = ContinuousClock.now + .seconds(20)
        while state.isBuilding && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        require(!state.isBuilding, "build timed out")
    }

    @discardableResult
    private static func requireVolume(
        _ formula: String, _ first: (String, String), _ second: (String, String), _ thickness: String,
        expected: Double, tolerance: Double
    ) throws -> Solid {
        let input = try FormulaSolidInput(formula: formula, first: first, second: second, thickness: thickness)
        let solid = try FormulaSolid(input).makeSolid(segments: 96)
        let error = abs(Double(solid.volume) - expected) / expected
        require(solid.isValid && error <= tolerance, "\(formula): volume \(solid.volume), expected \(expected)")
        print("\(formula): volume \(solid.volume), expected \(expected)")
        return solid
    }

    private static func requireFailure(
        _ formula: String, _ first: (String, String), _ second: (String, String), _ thickness: String,
        matches: (any Error) -> Bool
    ) {
        do {
            let input = try FormulaSolidInput(formula: formula, first: first, second: second, thickness: thickness)
            _ = try FormulaSolid(input).makeSolid(segments: 32)
        } catch {
            require(matches(error), "\(formula): unexpected error \(error)")
            print("\(formula): \(error.localizedDescription)")
            return
        }
        fatalError("\(formula) must fail")
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() { fatalError(message) }
    }
}
