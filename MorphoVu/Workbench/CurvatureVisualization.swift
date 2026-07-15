import CoreGraphics
import Foundation
import Observation
import simd
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum CurvatureQuantity: String, CaseIterable, Identifiable, Sendable {
    case gaussian
    case mean

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gaussian: "Gaussian"
        case .mean: "Mean"
        }
    }

    var unit: String {
        switch self {
        case .gaussian: "1/unit²"
        case .mean: "1/unit"
        }
    }
}

enum CurvatureScaleMode: String, CaseIterable, Identifiable, Sendable {
    case linear
    case signedAsinh

    var id: String { rawValue }

    var title: String {
        switch self {
        case .linear: "Linear"
        case .signedAsinh: "Signed asinh"
        }
    }
}

enum CurvatureRangeMode: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case fixed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Auto 98%"
        case .fixed: "Fixed"
        }
    }
}

struct CurvatureRGBA: Codable, Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double = 1

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(_ color: Color) {
#if os(macOS)
        let converted = NSColor(color).usingColorSpace(.sRGB) ?? .white
        red = Double(converted.redComponent)
        green = Double(converted.greenComponent)
        blue = Double(converted.blueComponent)
        alpha = Double(converted.alphaComponent)
#else
        let converted = UIColor(color)
        var r: CGFloat = 1
        var g: CGFloat = 1
        var b: CGFloat = 1
        var a: CGFloat = 1
        converted.getRed(&r, green: &g, blue: &b, alpha: &a)
        red = Double(r)
        green = Double(g)
        blue = Double(b)
        alpha = Double(a)
#endif
    }

    func interpolated(to other: CurvatureRGBA, fraction: Double) -> CurvatureRGBA {
        let t = min(1, max(0, fraction))
        return CurvatureRGBA(
            red: red + (other.red - red) * t,
            green: green + (other.green - green) * t,
            blue: blue + (other.blue - blue) * t,
            alpha: alpha + (other.alpha - alpha) * t
        )
    }
}

struct CurvaturePalette: Codable, Equatable, Sendable {
    /// Stops are ordered from the negative extreme to the positive extreme.
    var colors: [CurvatureRGBA]

    static let spectrum = CurvaturePalette(colors: [
        CurvatureRGBA(red: 0.55, green: 0.12, blue: 0.80), // purple, -max
        CurvatureRGBA(red: 0.05, green: 0.32, blue: 1.00), // blue
        CurvatureRGBA(red: 0.00, green: 0.67, blue: 0.24), // green
        CurvatureRGBA(red: 0.50, green: 1.00, blue: 0.00), // chartreuse, zero
        CurvatureRGBA(red: 1.00, green: 0.92, blue: 0.00), // yellow
        CurvatureRGBA(red: 1.00, green: 0.48, blue: 0.00), // orange
        CurvatureRGBA(red: 1.00, green: 0.10, blue: 0.08)  // red, +max
    ])

    static let labels = [
        "− Maximum", "Negative ⅔", "Negative ⅓", "Zero",
        "Positive ⅓", "Positive ⅔", "+ Maximum"
    ]

    func color(at unitValue: Double) -> CurvatureRGBA {
        guard let first = colors.first, colors.last != nil else {
            return CurvatureRGBA(red: 1, green: 1, blue: 1)
        }
        guard colors.count > 1 else { return first }

        let value = min(1, max(0, unitValue))
        let position = value * Double(colors.count - 1)
        let lowerIndex = min(colors.count - 2, Int(position.rounded(.down)))
        return colors[lowerIndex].interpolated(
            to: colors[min(colors.count - 1, lowerIndex + 1)],
            fraction: position - Double(lowerIndex)
        )
    }

    var gradientStops: [Gradient.Stop] {
        guard colors.count > 1 else { return [] }
        return colors.enumerated().map { index, color in
            Gradient.Stop(
                color: color.color,
                location: Double(index) / Double(colors.count - 1)
            )
        }
    }
}

@MainActor
@Observable
final class CurvatureDisplayPreferences {
    private enum Key {
        static let enabled = "workbench.curvature.enabled"
        static let quantity = "workbench.curvature.quantity"
        static let scaleMode = "workbench.curvature.scaleMode"
        static let rangeMode = "workbench.curvature.rangeMode"
        static let fixedMaximum = "workbench.curvature.fixedMaximum"
        static let showLegend = "workbench.curvature.showLegend"
        static let palette = "workbench.curvature.palette"
    }

    private let defaults: UserDefaults

    var isEnabled: Bool { didSet { changed(Key.enabled, value: isEnabled) } }
    var quantity: CurvatureQuantity { didSet { changed(Key.quantity, value: quantity.rawValue) } }
    var scaleMode: CurvatureScaleMode { didSet { changed(Key.scaleMode, value: scaleMode.rawValue) } }
    var rangeMode: CurvatureRangeMode { didSet { changed(Key.rangeMode, value: rangeMode.rawValue) } }
    var fixedMaximum: Double { didSet { changed(Key.fixedMaximum, value: fixedMaximum) } }
    var showLegend: Bool { didSet { changed(Key.showLegend, value: showLegend) } }
    var palette: CurvaturePalette {
        didSet {
            if let data = try? JSONEncoder().encode(palette) {
                changed(Key.palette, value: data)
            } else {
                revision &+= 1
            }
        }
    }

    private(set) var revision = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Key.enabled) as? Bool ?? true
        quantity = CurvatureQuantity(rawValue: defaults.string(forKey: Key.quantity) ?? "") ?? .gaussian
        scaleMode = CurvatureScaleMode(rawValue: defaults.string(forKey: Key.scaleMode) ?? "") ?? .linear
        rangeMode = CurvatureRangeMode(rawValue: defaults.string(forKey: Key.rangeMode) ?? "") ?? .automatic
        let storedMaximum = defaults.double(forKey: Key.fixedMaximum)
        fixedMaximum = storedMaximum > 0 ? storedMaximum : 1
        showLegend = defaults.object(forKey: Key.showLegend) as? Bool ?? true
        if let data = defaults.data(forKey: Key.palette),
           let decoded = try? JSONDecoder().decode(CurvaturePalette.self, from: data),
           decoded.colors.count >= 2 {
            palette = decoded
        } else {
            palette = .spectrum
        }
    }

    func setPaletteColor(_ color: Color, at index: Int) {
        guard palette.colors.indices.contains(index) else { return }
        palette.colors[index] = CurvatureRGBA(color)
    }

    func resetPalette() {
        palette = .spectrum
    }

    private func changed(_ key: String, value: Any) {
        defaults.set(value, forKey: key)
        revision &+= 1
    }
}

nonisolated struct MeshCurvatureField: Equatable, Sendable {
    let gaussian: [Float]
    let mean: [Float]

    func values(for quantity: CurvatureQuantity) -> [Float] {
        switch quantity {
        case .gaussian: gaussian
        case .mean: mean
        }
    }

    static func calculate(
        positions: [SIMD3<Float>],
        normals suppliedNormals: [SIMD3<Float>],
        indices: [UInt32]
    ) -> MeshCurvatureField? {
        guard !positions.isEmpty, indices.count >= 3 else { return nil }

        let count = positions.count
        let points = positions.map { SIMD3<Double>(Double($0.x), Double($0.y), Double($0.z)) }
        var angleSums = Array(repeating: 0.0, count: count)
        var areas = Array(repeating: 0.0, count: count)
        var laplacians = Array(repeating: SIMD3<Double>.zero, count: count)
        var normalSums = Array(repeating: SIMD3<Double>.zero, count: count)

        var triangle = 0
        while triangle + 2 < indices.count {
            let i0 = Int(indices[triangle])
            let i1 = Int(indices[triangle + 1])
            let i2 = Int(indices[triangle + 2])
            triangle += 3
            guard i0 < count, i1 < count, i2 < count else { continue }

            let p0 = points[i0]
            let p1 = points[i1]
            let p2 = points[i2]
            let e01 = p1 - p0
            let e02 = p2 - p0
            let faceNormal = simd_cross(e01, e02)
            let twiceArea = simd_length(faceNormal)
            guard twiceArea > 1e-14 else { continue }

            let e10 = p0 - p1
            let e12 = p2 - p1
            let e20 = p0 - p2
            let e21 = p1 - p2

            let angle0 = cornerAngle(e01, e02)
            let angle1 = cornerAngle(e10, e12)
            let angle2 = cornerAngle(e20, e21)
            angleSums[i0] += angle0
            angleSums[i1] += angle1
            angleSums[i2] += angle2

            let thirdArea = twiceArea / 6
            areas[i0] += thirdArea
            areas[i1] += thirdArea
            areas[i2] += thirdArea

            let cot0 = simd_dot(e01, e02) / twiceArea
            let cot1 = simd_dot(e10, e12) / twiceArea
            let cot2 = simd_dot(e20, e21) / twiceArea
            laplacians[i0] += cot2 * (p1 - p0) + cot1 * (p2 - p0)
            laplacians[i1] += cot2 * (p0 - p1) + cot0 * (p2 - p1)
            laplacians[i2] += cot1 * (p0 - p2) + cot0 * (p1 - p2)

            normalSums[i0] += faceNormal
            normalSums[i1] += faceNormal
            normalSums[i2] += faceNormal
        }

        let hasSuppliedNormals = suppliedNormals.count == count
        var gaussian = Array(repeating: Float.zero, count: count)
        var mean = Array(repeating: Float.zero, count: count)

        for index in 0..<count where areas[index] > 1e-14 {
            let gaussianValue = (2 * Double.pi - angleSums[index]) / areas[index]
            gaussian[index] = finiteFloat(gaussianValue)

            let laplaceBeltrami = laplacians[index] / (2 * areas[index])
            let normal: SIMD3<Double>
            if hasSuppliedNormals {
                let supplied = suppliedNormals[index]
                normal = normalizedOrZero(SIMD3(Double(supplied.x), Double(supplied.y), Double(supplied.z)))
            } else {
                normal = normalizedOrZero(normalSums[index])
            }
            // With outward normals, the cotangent Laplacian of a convex surface
            // points inward. Negating produces positive mean curvature for a sphere.
            mean[index] = finiteFloat(-0.5 * simd_dot(laplaceBeltrami, normal))
        }

        return MeshCurvatureField(gaussian: gaussian, mean: mean)
    }
}

nonisolated struct CurvatureMapping: Equatable, Sendable {
    let textureCoordinates: [SIMD2<Float>]
    let maximumMagnitude: Float

    static func make(
        values: [Float],
        scaleMode: CurvatureScaleMode,
        rangeMode: CurvatureRangeMode,
        fixedMaximum: Double
    ) -> CurvatureMapping {
        let maximum = displayMaximum(
            values: values,
            rangeMode: rangeMode,
            fixedMaximum: fixedMaximum
        )
        let knee = max(maximum * 0.05, Float.leastNormalMagnitude)
        let denominator = asinh(maximum / knee)

        let coordinates = values.map { value -> SIMD2<Float> in
            guard value.isFinite else { return SIMD2(0.5, 0.5) }
            let signedUnit: Float
            switch scaleMode {
            case .linear:
                signedUnit = value / maximum
            case .signedAsinh:
                signedUnit = asinh(value / knee) / denominator
            }
            let unit = 0.5 + 0.5 * min(1, max(-1, signedUnit))
            return SIMD2(unit, 0.5)
        }
        return CurvatureMapping(textureCoordinates: coordinates, maximumMagnitude: maximum)
    }

    static func displayMaximum(
        values: [Float],
        rangeMode: CurvatureRangeMode,
        fixedMaximum: Double
    ) -> Float {
        if rangeMode == .fixed {
            return max(Float(fixedMaximum), 1e-12)
        }

        let magnitudes = values.lazy
            .filter(\.isFinite)
            .map(abs)
            .sorted()
        guard let absoluteMaximum = magnitudes.last, absoluteMaximum > 1e-12 else { return 1 }

        let percentileIndex = min(
            magnitudes.count - 1,
            Int((Double(magnitudes.count - 1) * 0.98).rounded())
        )
        let percentile = magnitudes[percentileIndex]
        return percentile > 1e-12 ? percentile : absoluteMaximum
    }
}

nonisolated private func cornerAngle(_ first: SIMD3<Double>, _ second: SIMD3<Double>) -> Double {
    atan2(simd_length(simd_cross(first, second)), simd_dot(first, second))
}

nonisolated private func normalizedOrZero(_ value: SIMD3<Double>) -> SIMD3<Double> {
    let length = simd_length(value)
    return length > 1e-14 ? value / length : .zero
}

nonisolated private func finiteFloat(_ value: Double) -> Float {
    value.isFinite ? Float(value) : 0
}
