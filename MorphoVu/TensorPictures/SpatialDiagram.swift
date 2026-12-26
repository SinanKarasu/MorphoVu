import simd

/// A picture made of mathematical objects in space: curves, arrows, surfaces and labels.
///
/// It knows nothing about RealityKit or about where the objects came from, so DiffLang
/// maps can produce it now, and a TikZ reader later. Lengths are mathematical units and
/// z points up; whoever draws it chooses the scale and turns it to face the viewer.
nonisolated struct SpatialDiagram: Hashable, Sendable {
    struct Color: Hashable, Sendable {
        var red, green, blue: Float
        var opacity: Float = 1

        func mixed(with other: Color, _ amount: Float) -> Color {
            func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * amount }
            return Color(red: mix(red, other.red), green: mix(green, other.green),
                         blue: mix(blue, other.blue), opacity: mix(opacity, other.opacity))
        }
    }

    /// The radius of a curve or arrow is for visibility only and has no meaning.
    struct Curve: Hashable, Sendable {
        var points: [SIMD3<Float>]
        var radius: Float
        var color: Color
    }

    struct Arrow: Hashable, Sendable {
        var tail, tip: SIMD3<Float>
        var radius: Float
        var color: Color
    }

    /// Seen from both sides. Triangles are counterclockwise about their normals.
    struct Surface: Hashable, Sendable {
        var positions: [SIMD3<Float>]
        var normals: [SIMD3<Float>]
        var indices: [UInt32]
        var color: Color
    }

    struct Label: Hashable, Sendable {
        var text: String
        var position: SIMD3<Float>
        /// Height of the letters.
        var size: Float
        var color: Color
    }

    var curves: [Curve] = []
    var arrows: [Arrow] = []
    var surfaces: [Surface] = []
    var labels: [Label] = []
}
