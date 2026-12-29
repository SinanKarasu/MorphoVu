import DiffLangSwiftCore
import DiffLangSymEngineAdapter
import Foundation
import ManifoldKit
import simd

/// What the user enters to describe a solid by formula.
struct FormulaSolidInput: Equatable, Sendable {
    /// What was entered: one formula, or a DiffLang program that declares a map.
    let formula: String
    let surface: ParametricSurface
    /// Ranges of the first and second parameter: x and y, or u and v.
    var first: ClosedRange<Double>
    var second: ClosedRange<Double>
    /// The solid extends half of this to each side of the surface.
    var thickness: Double

    /// Bounds and thickness accept constant expressions such as `2*pi`, so a full
    /// turn is exact and its two ends meet.
    init(
        formula: String,
        first: (from: String, to: String),
        second: (from: String, to: String),
        thickness: String
    ) throws {
        func range(_ bounds: (from: String, to: String)) throws -> ClosedRange<Double> {
            let from = try Self.constant(bounds.from), to = try Self.constant(bounds.to)
            guard from < to else { throw FormulaSolidError.emptyRange }
            return from...to
        }
        self.formula = formula
        surface = try ParametricSurface(formula: formula)
        self.first = try range(first)
        self.second = try range(second)
        self.thickness = try Self.constant(thickness)
        guard self.thickness > 0 else { throw FormulaSolidError.invalidThickness }
    }

    /// Reads a map from a surface into space. The ranges come from its chart, whose open
    /// ends are included, so that a full turn closes.
    init(program: String, map: String, thickness: String) throws {
        formula = program
        surface = try ParametricSurface(
            map: map, in: GeometryReferenceRuntime().run(GeometryProgramParser().parse(program)))
        let ranges = try surface.coordinates.map { coordinate in
            guard let lower = coordinate.lowerBound, let upper = coordinate.upperBound else {
                throw FormulaSolidError.unbounded(coordinate.name)
            }
            return lower...upper
        }
        (first, second) = (ranges[0], ranges[1])
        self.thickness = try Self.constant(thickness)
        guard self.thickness > 0 else { throw FormulaSolidError.invalidThickness }
    }

    private static func constant(_ text: String) throws -> Double {
        guard let program = try? GeometryProgramParser().parse(text), program.statements.count == 1,
              case .expression(let node) = program.statements[0].form,
              let kernel = try? ScalarKernel(outputs: [node], parameters: []),
              let value = kernel.evaluate([]) else {
            throw FormulaSolidError.notANumber(text)
        }
        return value[0]
    }
}

enum FormulaSolidError: LocalizedError, Equatable {
    case notANumber(String)
    case emptyRange
    case unbounded(String)
    case invalidThickness
    case undefined(parameters: [String], at: SIMD2<Double>)
    case singular(parameters: [String], at: SIMD2<Double>)
    case tooThick(parameters: [String], at: SIMD2<Double>)
    case notASolid

    nonisolated var errorDescription: String? {
        switch self {
        case .notANumber(let text):
            "“\(text)” is not a number."
        case .emptyRange:
            "Each range needs a start below its end."
        case .unbounded(let name):
            "The range of \(name) must be finite to be drawn."
        case .invalidThickness:
            "Thickness must be a positive number."
        case .undefined(let names, let point):
            "The formula or its derivative is undefined at \(Self.describe(names, point))."
        case .singular(let names, let point):
            "The surface has no normal at \(Self.describe(names, point)). Adjust the range to avoid that point."
        case .tooThick(let names, let point):
            "The surface bends too sharply near \(Self.describe(names, point)) for this thickness and mesh resolution."
        case .notASolid:
            "Manifold could not build a closed solid from this surface."
        }
    }

    private nonisolated static func describe(_ names: [String], _ point: SIMD2<Double>) -> String {
        String(format: "%@ = %.4g, %@ = %.4g", names[0], point.x, names[1], point.y)
    }
}

/// Formula → SemanticNode → SymEngine partial derivatives → Swift kernel → Manifold.
///
/// The surface r(p, q) is thickened along its unit normal
/// n = (∂r/∂p × ∂r/∂q) / |∂r/∂p × ∂r/∂q|, giving the two sheets r ± (h/2) n,
/// and closed with walls along the edges of the parameter rectangle.
struct FormulaSolid: Sendable {
    let input: FormulaSolidInput
    let kernel: ScalarKernel

    /// The symbolic step. It runs on the main actor because the visionOS build of
    /// SymEngine is not thread safe and the CSym tab uses it from there too.
    @MainActor
    init(_ input: FormulaSolidInput) throws {
        self.input = input
        kernel = try input.surface
            .jacobianKernel(derivative: SymEngineDifferentiator().derivative(of:withRespectTo:))
    }

    /// Samples the surface on a `segments` × `segments` grid and builds the solid.
    nonisolated func makeSolid(segments: Int) throws -> Solid {
        let mesh = try makeMesh(segments: segments)
        guard let solid = Solid(positions: mesh.positions, indices: mesh.indices) else {
            throw FormulaSolidError.notASolid
        }
        return solid
    }

    private struct Sample {
        var position: SIMD3<Double>
        var normal: SIMD3<Double>
    }

    nonisolated func makeMesh(segments: Int) throws -> (positions: [SIMD3<Float>], indices: [UInt32]) {
        let stride = segments + 1
        let samples = try sampleGrid(segments: segments)

        // A parameter whose two ends meet, like the angle around a torus, joins up
        // instead of getting walls.
        let extent = samples.reduce(0) { max($0, simd_reduce_max(simd_abs($1.position))) }
        func meets(_ a: Sample, _ b: Sample) -> Bool {
            simd_distance(a.position, b.position) <= 1e-9 * max(extent, 1e-300)
                && simd_distance(a.normal, b.normal) <= 1e-6
        }
        let wrapsFirst = (0..<stride).allSatisfy { meets(samples[$0 * stride], samples[$0 * stride + segments]) }
        let wrapsSecond = (0..<stride).allSatisfy { meets(samples[$0], samples[segments * stride + $0]) }
        let columns = wrapsFirst ? segments : stride
        let rows = wrapsSecond ? segments : stride

        let half = input.thickness / 2
        func sheet(_ side: Double) -> [SIMD3<Double>] {
            (0..<rows).flatMap { row in
                (0..<columns).map { column in
                    let sample = samples[row * stride + column]
                    return sample.position + side * half * sample.normal
                }
            }
        }
        let upper = sheet(1), lower = sheet(-1)
        let offset = UInt32(upper.count)
        func index(_ column: Int, _ row: Int) -> Int { (row % rows) * columns + column % columns }

        var indices: [UInt32] = []
        for row in 0..<segments {
            for column in 0..<segments {
                let a = index(column, row), b = index(column + 1, row)
                let c = index(column + 1, row + 1), d = index(column, row + 1)
                for (i, j, k) in [(a, b, c), (a, c, d)] {
                    // Beyond the bending radius an offset sheet turns inside out.
                    for points in [upper, lower] {
                        let facing = simd_cross(points[j] - points[i], points[k] - points[i])
                        guard simd_dot(facing, samples[row * stride + column].normal) > 0 else {
                            throw FormulaSolidError.tooThick(
                                parameters: kernel.parameters, at: parameter(column, row, segments: segments))
                        }
                    }
                    indices += [UInt32(i), UInt32(j), UInt32(k)]
                    indices += [UInt32(k) + offset, UInt32(j) + offset, UInt32(i) + offset]
                }
            }
        }

        // Each wall runs along a sheet edge, against the direction the upper sheet uses.
        func wall(_ a: Int, _ b: Int) {
            let (a, b) = (UInt32(a), UInt32(b))
            indices += [b, a, a + offset, b, a + offset, b + offset]
        }
        for step in 0..<segments {
            if !wrapsSecond {
                wall(index(step, 0), index(step + 1, 0))
                wall(index(step + 1, segments), index(step, segments))
            }
            if !wrapsFirst {
                wall(index(segments, step), index(segments, step + 1))
                wall(index(0, step + 1), index(0, step))
            }
        }
        return ((upper + lower).map { SIMD3<Float>($0) }, indices)
    }

    private nonisolated func parameter(_ column: Int, _ row: Int, segments: Int) -> SIMD2<Double> {
        func value(_ range: ClosedRange<Double>, _ step: Int) -> Double {
            let t = Double(step) / Double(segments)
            return (1 - t) * range.lowerBound + t * range.upperBound
        }
        return SIMD2(value(input.first, column), value(input.second, row))
    }

    private nonisolated func sampleGrid(segments: Int) throws -> [Sample] {
        var samples: [Sample] = []
        samples.reserveCapacity((segments + 1) * (segments + 1))
        var workspace: [Double] = []
        for row in 0...segments {
            for column in 0...segments {
                let point = parameter(column, row, segments: segments)
                guard let v = kernel.evaluate([point.x, point.y], workspace: &workspace) else {
                    throw FormulaSolidError.undefined(parameters: kernel.parameters, at: point)
                }
                let first = SIMD3(v[3], v[4], v[5]), second = SIMD3(v[6], v[7], v[8])
                let normal = simd_cross(first, second)
                let length = simd_length(normal)
                guard length > 1e-9 * simd_length(first) * simd_length(second), length > 0 else {
                    throw FormulaSolidError.singular(parameters: kernel.parameters, at: point)
                }
                samples.append(Sample(position: SIMD3(v[0], v[1], v[2]), normal: normal / length))
            }
        }
        return samples
    }
}
