import Observation
import ManifoldKit
import SwiftUI
import simd

enum MorphoPresetGroup: String, CaseIterable, Identifiable, Codable, Sendable {
    case primitives
    case csg

    nonisolated var id: String { rawValue }

    nonisolated var title: String {
        switch self {
        case .primitives:
            return "Primitives"
        case .csg:
            return "CSG Presets"
        }
    }
}

enum MorphoMeshResolution: String, CaseIterable, Identifiable, Sendable {
    case low
    case medium
    case high
    case ultra

    nonisolated var id: String { rawValue }

    nonisolated var title: String {
        rawValue.capitalized
    }

    nonisolated var summary: String {
        switch self {
        case .low:
            return "Fast iteration with visibly coarse tessellation."
        case .medium:
            return "Balanced source geometry for interactive exploration."
        case .high:
            return "The original MorphoVu source resolution."
        case .ultra:
            return "Dense source geometry for close inspection."
        }
    }

    nonisolated func segments(from baseline: Int, minimum: Int = 8) -> Int {
        let scale: Double
        switch self {
        case .low:
            scale = 0.375
        case .medium:
            scale = 0.625
        case .high:
            scale = 1
        case .ultra:
            scale = 1.5
        }
        return max(minimum, Int((Double(baseline) * scale).rounded()))
    }
}

enum CurvatureRefinementLevel: Int, CaseIterable, Identifiable, Sendable {
    case off = 1
    case cautious = 2
    case preemptive = 3
    case anticipatory = 4

    nonisolated var id: Int { rawValue }

    nonisolated var title: String {
        switch self {
        case .off:
            return "Off"
        case .cautious:
            return "Cautious"
        case .preemptive:
            return "Preemptive"
        case .anticipatory:
            return "Anticipatory"
        }
    }

    nonisolated var detail: String {
        switch self {
        case .off:
            return "Analyze the source mesh as-is."
        case .cautious:
            return "2× subdivision before curvature analysis."
        case .preemptive:
            return "3× subdivision; the original MorphoVu behavior."
        case .anticipatory:
            return "4× subdivision for the most detailed analysis."
        }
    }

    nonisolated var divisions: Int { rawValue }
}

enum MorphoPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case sphere
    case cube
    case cylinder
    case cone
    case torus
    case sphereMinusCube
    case twinSpheres
    case sphereCubeIntersection

    nonisolated var id: String { rawValue }

    nonisolated var title: String {
        switch self {
        case .sphere:
            return "Sphere"
        case .cube:
            return "Cube"
        case .cylinder:
            return "Cylinder"
        case .cone:
            return "Cone"
        case .torus:
            return "Torus"
        case .sphereMinusCube:
            return "Sphere - Cube"
        case .twinSpheres:
            return "Twin Spheres"
        case .sphereCubeIntersection:
            return "Sphere Intersect Cube"
        }
    }

    nonisolated var summary: String {
        switch self {
        case .sphere:
            return "High-resolution sphere for baseline shading and navigation."
        case .cube:
            return "Simple box primitive to sanity-check axes and lighting."
        case .cylinder:
            return "Round wall shape useful for testing smooth normals."
        case .cone:
            return "Single-tip primitive for sharper lighting transitions."
        case .torus:
            return "Closed ring with richer curvature than the basic primitives."
        case .sphereMinusCube:
            return "Difference example showing a boolean cut through a sphere."
        case .twinSpheres:
            return "Union example with overlapping curved solids."
        case .sphereCubeIntersection:
            return "Intersection example with a compact combined volume."
        }
    }

    nonisolated var symbolName: String {
        switch self {
        case .sphere:
            return "circle.fill"
        case .cube:
            return "cube.fill"
        case .cylinder:
            return "cylinder.fill"
        case .cone:
            return "pyramid.fill"
        case .torus:
            return "circle.dotted"
        case .sphereMinusCube:
            return "minus.circle"
        case .twinSpheres:
            return "plus.circle"
        case .sphereCubeIntersection:
            return "scope"
        }
    }

    nonisolated var group: MorphoPresetGroup {
        switch self {
        case .sphere, .cube, .cylinder, .cone, .torus:
            return .primitives
        case .sphereMinusCube, .twinSpheres, .sphereCubeIntersection:
            return .csg
        }
    }

    nonisolated func makeSolid(resolution: MorphoMeshResolution = .high) -> Solid {
        switch self {
        case .sphere:
            return .sphere(radius: 1.0, segments: resolution.segments(from: 64))
        case .cube:
            return .cube(size: SIMD3(1.4, 1.4, 1.4))
        case .cylinder:
            return .cylinder(
                height: 1.7,
                radius: 0.72,
                segments: resolution.segments(from: 64)
            )
        case .cone:
            return .cone(
                height: 1.7,
                radius: 0.82,
                segments: resolution.segments(from: 64)
            )
        case .torus:
            return .torus(
                majorRadius: 1.0,
                minorRadius: 0.32,
                toroidalSegments: resolution.segments(from: 72),
                poloidalSegments: resolution.segments(from: 24)
            )
        case .sphereMinusCube:
            let sphere = Solid.sphere(
                radius: 1.0,
                segments: resolution.segments(from: 64)
            )
            return sphere - Solid.cube(size: SIMD3(0.8, 0.8, 0.8))
        case .twinSpheres:
            let segments = resolution.segments(from: 32)
            let left = Solid.sphere(radius: 0.8, segments: segments)
                .translated(by: SIMD3(-0.5, 0, 0))
            let right = Solid.sphere(radius: 0.8, segments: segments)
                .translated(by: SIMD3(0.5, 0, 0))
            return left + right
        case .sphereCubeIntersection:
            let sphere = Solid.sphere(
                radius: 1.2,
                segments: resolution.segments(from: 32)
            )
            return sphere ^ Solid.cube(size: SIMD3(1.4, 1.4, 1.4))
        }
    }
}

@MainActor
@Observable
final class MorphoWorkbenchState {
    let curvaturePreferences = CurvatureDisplayPreferences()

    var selectedPreset: MorphoPreset = .sphere {
        didSet {
            requestedFormula = nil
            rebuildShape()
        }
    }

    /// The formula last asked for, or nil while a preset is selected.
    private(set) var requestedFormula: FormulaSolidInput?
    /// The formula `solid` was built from, or nil if it came from a preset. It
    /// differs from `requestedFormula` during a build and after a failed one.
    private(set) var builtFormula: FormulaSolidInput?

    var meshResolution: MorphoMeshResolution = .high {
        didSet {
            guard meshResolution != oldValue else { return }
            rebuildShape()
        }
    }

    // TODO: Restore `.preemptive` once ManifoldCore interpolates curvature across
    // refined points. Refinement currently reports zero curvature inside flat
    // triangles and spikes at their corners. See Docs/CurvatureColoring.md.
    var curvatureRefinement: CurvatureRefinementLevel = .off {
        didSet {
            guard curvatureRefinement != oldValue else { return }
            rebuildShape()
        }
    }

    private(set) var solid: Solid = .sphere()
    private(set) var meshData: MeshData?
    private(set) var curvatureField: MeshCurvatureField?
    private(set) var isBuilding = false
    private(set) var buildRevision = 0
    private(set) var lastError: String?
    private var buildRequest = 0

    init() {
        rebuildShape()
    }

    /// Describes the shape on screen.
    var shape: MorphoPresetPayload {
        builtFormula.map(MorphoPresetPayload.init) ?? MorphoPresetPayload(selectedPreset)
    }

    func build(_ formula: FormulaSolidInput) {
        requestedFormula = formula
        rebuildShape()
    }

    var geometryEnvelope: MorphoGeometryEnvelope {
        MorphoGeometryEnvelope(
            preset: shape,
            formula: builtFormula.map(MorphoFormulaPayload.init),
            meshRevision: buildRevision,
            vertexCount: solid.vertexCount,
            triangleCount: solid.triangleCount,
            isValid: solid.isValid,
            volume: solid.volume,
            surfaceArea: solid.surfaceArea
        )
    }

    var contractText: String {
        MorphoJSON.prettyString(geometryEnvelope)
    }

    var groupedPresets: [(MorphoPresetGroup, [MorphoPreset])] {
        MorphoPresetGroup.allCases.map { group in
            (group, MorphoPreset.allCases.filter { $0.group == group })
        }
    }

    func rebuildShape() {
        buildRequest &+= 1
        let request = buildRequest
        isBuilding = true
        lastError = nil

        let preset = selectedPreset
        let resolution = meshResolution
        let formula = requestedFormula
        let makeSolid: @Sendable () throws -> Solid
        do {
            if let formula {
                let formulaSolid = try FormulaSolid(formula)
                makeSolid = { try formulaSolid.makeSolid(segments: resolution.segments(from: 96)) }
            } else {
                makeSolid = { preset.makeSolid(resolution: resolution) }
            }
        } catch {
            fail(error)
            return
        }
        let refinementDivisions = curvatureRefinement.divisions
        Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) { () -> Result<(Solid, MeshData?, MeshCurvatureField?), any Error> in
                let solid: Solid
                do { solid = try makeSolid() } catch { return .failure(error) }
                let mesh = solid.meshData(
                    includingCurvature: true,
                    curvatureRefinement: refinementDivisions
                )
                let curvature = mesh.flatMap(MeshCurvatureField.init)
                return .success((solid, mesh, curvature))
            }.value

            guard let self, self.buildRequest == request else { return }
            let result: (Solid, MeshData?, MeshCurvatureField?)
            switch outcome {
            case .success(let built): result = built
            case .failure(let error):
                fail(error)
                return
            }
            builtFormula = formula
            solid = result.0
            meshData = result.1
            curvatureField = result.2
            buildRevision += 1
            isBuilding = false

            if result.1 == nil {
                lastError = "Mesh extraction returned no data for \(shape.title)."
            }
        }
    }

    /// Keeps the previous solid on screen and reports why the new one failed.
    private func fail(_ error: any Error) {
        lastError = error.localizedDescription
        isBuilding = false
    }
}
