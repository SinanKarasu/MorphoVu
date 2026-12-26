import DiffLangSwiftCore
import DiffLangSymEngineAdapter
import Foundation
import simd

/// How a map changes lengths at one point: the largest and smallest stretch.
nonisolated struct Stretch: Hashable, Sendable {
    let largest, smallest: Double

    var area: Double { largest * smallest }
    /// 1 for a circle, larger the flatter the ellipse.
    var flattening: Double { largest / smallest }

    /// The images `u`, `v` of two orthonormal tangent vectors determine the pullback
    /// metric [[u·u, u·v], [u·v, v·v]]. The stretches are the roots of its eigenvalues.
    init(_ u: SIMD3<Double>, _ v: SIMD3<Double>) {
        let mean = (simd_dot(u, u) + simd_dot(v, v)) / 2
        let half = (simd_dot(u, u) - simd_dot(v, v)) / 2
        let spread = (half * half + simd_dot(u, v) * simd_dot(u, v)).squareRoot()
        largest = (mean + spread).squareRoot()
        smallest = max(0, mean - spread).squareRoot()
    }
}

/// A point of a surface with two tangent vectors.
nonisolated struct TangentFrame: Hashable, Sendable {
    var point, u, v: SIMD3<Double>

    /// The side that stays outside: for u and v that turn clockwise as seen from there.
    var normal: SIMD3<Double> { simd_normalize(simd_cross(v, u)) }
    /// How lengths changed, if u and v are images of orthonormal vectors.
    var stretch: Stretch { Stretch(u, v) }
}

/// A map of space to itself, given as DiffLang text in x, y, z and one parameter,
/// together with its exact derivative.
nonisolated struct SpaceMap: Sendable {
    enum Failure: Error { case notThreeCoordinates }

    private let kernel: ScalarKernel

    /// Symbolic differentiation stays on the main actor: see `FormulaSolid.init`.
    @MainActor
    init(_ formula: String, parameter: String) throws {
        let statements = try GeometryProgramParser().parse(formula).statements
        guard statements.count == 1, case .expression(let node) = statements[0].form,
              case .application(SemanticSymbols.list, let components) = node, components.count == 3 else {
            throw Failure.notThreeCoordinates
        }
        let differentiator = SymEngineDifferentiator()
        let partials = try ["x", "y", "z"].flatMap { variable in
            try components.map { try differentiator.derivative(of: $0, withRespectTo: variable) }
        }
        kernel = try ScalarKernel(outputs: components + partials, parameters: ["x", "y", "z", parameter])
    }

    /// Moves the point by the map and the vectors by its derivative. Nil where the map
    /// is not defined.
    func carry(_ frame: TangentFrame, parameter: Double) -> TangentFrame? {
        let p = frame.point
        guard let v = kernel.evaluate([p.x, p.y, p.z, parameter]) else { return nil }
        func push(_ t: SIMD3<Double>) -> SIMD3<Double> {
            t.x * SIMD3(v[3], v[4], v[5]) + t.y * SIMD3(v[6], v[7], v[8]) + t.z * SIMD3(v[9], v[10], v[11])
        }
        return TangentFrame(point: SIMD3(v[0], v[1], v[2]), u: push(frame.u), v: push(frame.v))
    }
}

/// The parts that pictures of maps have in common.
nonisolated extension SpatialDiagram {
    /// Radius of the small circles before the map acts on them.
    static let circleRadius = 0.1

    private static let gridColor = Color(red: 0.62, green: 0.74, blue: 0.90)
    private static let sheetColor = Color(red: 0.30, green: 0.52, blue: 0.85, opacity: 0.22)
    private static let roundColor = Color(red: 0.10, green: 0.78, blue: 0.68)
    private static let flatColor = Color(red: 1.0, green: 0.45, blue: 0.10)
    private static let markColor = Color(red: 1.0, green: 0.84, blue: 0.25)
    private static let arrowColor = Color(red: 0.95, green: 0.25, blue: 0.45)

    /// The surface itself, transparent. Both arguments of `frame` run from 0 to 1, the
    /// first in the direction of u and the second in that of v.
    mutating func addSheet(rows: Int, columns: Int, _ frame: (Double, Double) -> TangentFrame?) {
        var sheet = Surface(positions: [], normals: [], indices: [], color: Self.sheetColor)
        for row in 0...rows {
            for column in 0...columns {
                guard let frame = frame(Double(row) / Double(rows), Double(column) / Double(columns)) else { return }
                sheet.positions.append(SIMD3(frame.point))
                sheet.normals.append(SIMD3(-frame.normal))
            }
        }
        let stride = UInt32(columns + 1)
        for row in 0..<UInt32(rows) {
            for column in 0..<UInt32(columns) {
                let i = row * stride + column
                sheet.indices += [i, i + stride, i + stride + 1, i, i + stride + 1, i + 1]
            }
        }
        surfaces.append(sheet)
    }

    mutating func addGridLine(segments: Int, _ frame: (Double) -> TangentFrame?) {
        let points = (0...segments).compactMap { step in
            frame(Double(step) / Double(segments)).map { SIMD3<Float>($0.point) }
        }
        curves.append(.init(points: points, radius: 0.008, color: Self.gridColor))
    }

    /// The image of a small circle, filled. Its color shows how far it is from round.
    mutating func addCircle(_ frame: TangentFrame) {
        let sides = 40
        // Fully orange at a ratio of 2 to 1.
        let flatness = min(1, max(0, log2(frame.stretch.flattening)))
        surfaces.append(.init(
            positions: [SIMD3(frame.point)] + (0..<sides).map {
                SIMD3(Self.rim(frame, 2 * .pi * Double($0) / Double(sides)))
            },
            normals: Array(repeating: SIMD3(-frame.normal), count: sides + 1),
            indices: (0..<UInt32(sides)).flatMap { [0, $0 + 1, ($0 + 1) % UInt32(sides) + 1] },
            color: Self.roundColor.mixed(with: Self.flatColor, Float(flatness))))
    }

    /// One circle singled out, with the images of two unit vectors and their lengths.
    mutating func addMarkedCircle(_ frame: TangentFrame) {
        let edge = (0...48).map { SIMD3<Float>(Self.rim(frame, 2 * .pi * Double($0) / 48)) }
        curves.append(.init(points: edge, radius: 0.014, color: Self.markColor))
        let normal = frame.normal
        for vector in [frame.u, frame.v] {
            // Raised so the arrows are not buried in the disc.
            let tail = frame.point + 0.015 * normal
            let tip = tail + 2.5 * Self.circleRadius * vector
            arrows.append(.init(tail: SIMD3(tail), tip: SIMD3(tip), radius: 0.012, color: Self.arrowColor))
            labels.append(.init(text: String(format: "×%.2f", simd_length(vector)),
                                position: SIMD3(tip + 0.09 * simd_normalize(vector) + 0.06 * normal),
                                size: 0.11, color: Self.arrowColor))
        }
    }

    /// The image of the circle of radius `circleRadius` in the tangent plane. It is an
    /// ellipse, drawn in the tangent plane of the image.
    private static func rim(_ frame: TangentFrame, _ t: Double) -> SIMD3<Double> {
        frame.point + circleRadius * (cos(t) * frame.u + sin(t) * frame.v)
    }
}
