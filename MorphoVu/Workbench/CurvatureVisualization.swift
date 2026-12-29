import CoreGraphics
import Foundation
import ManifoldKit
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

enum CurvatureSurfaceMode: String, CaseIterable, Identifiable, Sendable {
    case regular
    case rawMesh

    var id: String { rawValue }

    var title: String {
        switch self {
        case .regular: "Regular"
        case .rawMesh: "Raw mesh"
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
        static let surfaceMode = "workbench.curvature.surfaceMode"
        static let sharpAngle = "workbench.curvature.sharpAngle"
        static let rejectsOutliers = "workbench.curvature.rejectsOutliers"
    }

    private let defaults: UserDefaults

    var isEnabled: Bool { didSet { changed(Key.enabled, value: isEnabled) } }
    var quantity: CurvatureQuantity { didSet { changed(Key.quantity, value: quantity.rawValue) } }
    var scaleMode: CurvatureScaleMode { didSet { changed(Key.scaleMode, value: scaleMode.rawValue) } }
    var rangeMode: CurvatureRangeMode { didSet { changed(Key.rangeMode, value: rangeMode.rawValue) } }
    var fixedMaximum: Double { didSet { changed(Key.fixedMaximum, value: fixedMaximum) } }
    var showLegend: Bool { didSet { changed(Key.showLegend, value: showLegend) } }
    var surfaceMode: CurvatureSurfaceMode {
        didSet { changed(Key.surfaceMode, value: surfaceMode.rawValue) }
    }
    var sharpAngle: Double { didSet { changed(Key.sharpAngle, value: sharpAngle) } }
    var rejectsOutliers: Bool {
        didSet { changed(Key.rejectsOutliers, value: rejectsOutliers) }
    }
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
        surfaceMode = CurvatureSurfaceMode(
            rawValue: defaults.string(forKey: Key.surfaceMode) ?? ""
        ) ?? .regular
        let storedSharpAngle = defaults.double(forKey: Key.sharpAngle)
        sharpAngle = storedSharpAngle > 0 ? storedSharpAngle : 45
        rejectsOutliers = defaults.object(forKey: Key.rejectsOutliers) as? Bool ?? true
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
    let maxDihedralAngles: [Float]

    func values(for quantity: CurvatureQuantity) -> [Float] {
        switch quantity {
        case .gaussian: gaussian
        case .mean: mean
        }
    }

    init?(mesh: MeshData) {
        guard mesh.hasCurvature else { return nil }
        gaussian = mesh.gaussianCurvature
        // Manifold gives κ₁ + κ₂. Gray, like most books, calls half of that the mean curvature.
        mean = mesh.meanCurvature.map { $0 / 2 }
        maxDihedralAngles = mesh.maxDihedralAngles
    }
}

nonisolated struct CurvatureMapping: Equatable, Sendable {
    let textureCoordinates: [SIMD2<Float>]
    let maximumMagnitude: Float

    static func make(
        values: [Float],
        maxDihedralAngles: [Float] = [],
        surfaceMode: CurvatureSurfaceMode = .rawMesh,
        sharpAngle: Double = 45,
        rejectsOutliers: Bool = false,
        scaleMode: CurvatureScaleMode,
        rangeMode: CurvatureRangeMode,
        fixedMaximum: Double
    ) -> CurvatureMapping {
        let prepared = preparedValues(
            values: values,
            maxDihedralAngles: maxDihedralAngles,
            surfaceMode: surfaceMode,
            sharpAngle: sharpAngle,
            rejectsOutliers: rejectsOutliers
        )
        let maximum = displayMaximum(
            values: prepared,
            rangeMode: rangeMode,
            fixedMaximum: fixedMaximum
        )
        let knee = max(maximum * 0.05, Float.leastNormalMagnitude)
        let denominator = asinh(maximum / knee)

        let coordinates = prepared.map { value -> SIMD2<Float> in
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

    static func preparedValues(
        values: [Float],
        maxDihedralAngles: [Float],
        surfaceMode: CurvatureSurfaceMode,
        sharpAngle: Double,
        rejectsOutliers: Bool
    ) -> [Float] {
        guard surfaceMode == .regular else { return values }

        var accepted = values.indices.map { index in
            values[index].isFinite && (
                maxDihedralAngles.count != values.count ||
                maxDihedralAngles[index] < Float(sharpAngle)
            )
        }

        if rejectsOutliers {
            let candidates = values.indices.compactMap { accepted[$0] ? values[$0] : nil }.sorted()
            if candidates.count >= 16 {
                let lowerQuartile = percentile(candidates, fraction: 0.25)
                let upperQuartile = percentile(candidates, fraction: 0.75)
                let spread = upperQuartile - lowerQuartile
                // On a nearly uniform surface the quartiles almost coincide, so
                // ordinary mesh variation would fall outside the fences. A value
                // within a few percent of the typical one is never an outlier.
                let typical = max(abs(lowerQuartile), abs(upperQuartile))
                let tolerance = max(typical * 0.05, 1e-6)
                if spread > Float.leastNormalMagnitude {
                    let lowerFence = lowerQuartile - max(4.5 * spread, tolerance)
                    let upperFence = upperQuartile + max(4.5 * spread, tolerance)
                    for index in values.indices where accepted[index] {
                        accepted[index] = values[index] >= lowerFence && values[index] <= upperFence
                    }
                } else {
                    let center = (lowerQuartile + upperQuartile) * 0.5
                    let isolated = values.indices.filter {
                        accepted[$0] && abs(values[$0] - center) > tolerance
                    }
                    if isolated.count <= max(1, candidates.count / 50) {
                        for index in isolated {
                            accepted[index] = false
                        }
                    }
                }
            }
        }

        // Zero is the neutral value of a signed curvature palette. Singular
        // and rejected samples therefore do not smear an extreme color across
        // otherwise regular triangles.
        return values.indices.map { accepted[$0] ? values[$0] : 0 }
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

    private static func percentile(_ sorted: [Float], fraction: Double) -> Float {
        let index = min(
            sorted.count - 1,
            Int((Double(sorted.count - 1) * fraction).rounded())
        )
        return sorted[index]
    }
}
