import RealityKit
import simd
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Triangles for everything in a diagram that has the same color.
nonisolated struct DiagramMesh: Sendable {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var indices: [UInt32] = []

    /// RealityKit draws only the front of a triangle, so the back is added as well.
    mutating func add(_ surface: SpatialDiagram.Surface) {
        for side: Float in [1, -1] {
            let offset = UInt32(positions.count)
            positions += surface.positions
            normals += surface.normals.map { side * $0 }
            for corner in stride(from: 0, to: surface.indices.count, by: 3) {
                let (i, j, k) = (surface.indices[corner], surface.indices[corner + 1], surface.indices[corner + 2])
                indices += side > 0 ? [i + offset, j + offset, k + offset] : [k + offset, j + offset, i + offset]
            }
        }
    }

    /// A tube whose cross-section is carried along without twisting.
    mutating func add(_ curve: SpatialDiagram.Curve) {
        var points: [SIMD3<Float>] = []
        for point in curve.points where points.last.map({ simd_distance($0, point) > 1e-6 }) ?? true {
            points.append(point)
        }
        guard points.count > 1 else { return }
        var across = SIMD3<Float>.zero
        var rings: [(center: SIMD3<Float>, direction: SIMD3<Float>, radius: Float)] = []
        for i in points.indices {
            let direction = points[min(i + 1, points.count - 1)] - points[max(i - 1, 0)]
            // Zero only where the curve turns straight back.
            let unit = simd_length(direction) > 0 ? simd_normalize(direction) : rings.last?.direction ?? [0, 0, 1]
            rings.append((points[i], unit, curve.radius))
        }
        addRings(rings, across: &across)
    }

    mutating func add(_ arrow: SpatialDiagram.Arrow) {
        let along = arrow.tip - arrow.tail
        let length = simd_length(along)
        guard length > 1e-6 else { return }
        let direction = along / length
        let head = min(6 * arrow.radius, length / 2)
        let neck = arrow.tip - head * direction
        var across = SIMD3<Float>.zero
        addRings([(arrow.tail, direction, 0), (arrow.tail, direction, arrow.radius), (neck, direction, arrow.radius),
                  (neck, direction, 2.4 * arrow.radius), (arrow.tip, direction, 0)], across: &across)
    }

    private mutating func addRings(_ rings: [(center: SIMD3<Float>, direction: SIMD3<Float>, radius: Float)],
                                   across: inout SIMD3<Float>) {
        let sides: UInt32 = 8
        let offset = UInt32(positions.count)
        for ring in rings {
            across -= simd_dot(across, ring.direction) * ring.direction
            if simd_length(across) < 1e-3 {
                let axis: SIMD3<Float> = abs(ring.direction.z) < 0.9 ? [0, 0, 1] : [1, 0, 0]
                across = simd_cross(axis, ring.direction)
            }
            across = simd_normalize(across)
            let up = simd_cross(ring.direction, across)
            for side in 0..<sides {
                let angle = 2 * Float.pi * Float(side) / Float(sides)
                let normal = cos(angle) * across + sin(angle) * up
                positions.append(ring.center + ring.radius * normal)
                normals.append(normal)
            }
        }
        for ring in 0..<UInt32(rings.count - 1) {
            for side in 0..<sides {
                let next = (side + 1) % sides
                let a = offset + ring * sides + side, b = offset + ring * sides + next
                indices += [a, b, b + sides, a, b + sides, a + sides]
            }
        }
    }
}

/// Shows a `SpatialDiagram` in RealityKit. The same entity works in a window on the Mac
/// and in a volume or an immersive space on Vision Pro.
@MainActor
final class SpatialDiagramEntity {
    /// Place and scale this one. One mathematical unit is one meter at scale 1.
    let root = Entity()
    /// Turns the diagram's z axis upward, which is y in RealityKit.
    private let content = Entity()
    private var parts: [SpatialDiagram.Color: ModelEntity] = [:]
    private var labels: [ModelEntity] = []
    private var shown: SpatialDiagram?

    init() {
        content.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        root.addChild(content)
    }

    func show(_ diagram: SpatialDiagram) throws {
        guard diagram != shown else { return }
        var meshes: [SpatialDiagram.Color: DiagramMesh] = [:]
        diagram.surfaces.forEach { meshes[$0.color, default: .init()].add($0) }
        diagram.curves.forEach { meshes[$0.color, default: .init()].add($0) }
        diagram.arrows.forEach { meshes[$0.color, default: .init()].add($0) }

        for (color, entity) in parts where meshes[color] == nil {
            entity.removeFromParent()
            parts[color] = nil
        }
        for (color, mesh) in meshes where !mesh.indices.isEmpty {
            var descriptor = MeshDescriptor(name: "spatial-diagram")
            descriptor.positions = MeshBuffer(mesh.positions)
            descriptor.normals = MeshBuffer(mesh.normals)
            descriptor.primitives = .triangles(mesh.indices)
            let resource = try MeshResource.generate(from: [descriptor])
            if let entity = parts[color] {
                entity.model?.mesh = resource
            } else {
                let entity = ModelEntity(mesh: resource, materials: [Self.material(color)])
                parts[color] = entity
                content.addChild(entity)
            }
        }
        showLabels(diagram.labels)
        shown = diagram
    }

    private func showLabels(_ new: [SpatialDiagram.Label]) {
        while labels.count > new.count { labels.removeLast().removeFromParent() }
        while labels.count < new.count {
            let entity = ModelEntity()
            entity.components.set(BillboardComponent())
            content.addChild(entity)
            labels.append(entity)
        }
        for (index, label) in new.enumerated() {
            let entity = labels[index]
            entity.position = label.position
            guard shown == nil || shown!.labels.count <= index || shown!.labels[index].text != label.text
                    || shown!.labels[index].size != label.size || shown!.labels[index].color != label.color else { continue }
            let mesh = MeshResource.generateText(
                label.text, extrusionDepth: 0.002, font: .systemFont(ofSize: CGFloat(label.size), weight: .semibold),
                containerFrame: .zero, alignment: .center, lineBreakMode: .byClipping)
            let text = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: Self.platformColor(label.color))])
            text.position = -mesh.bounds.center
            entity.children.removeAll()
            entity.addChild(text)
        }
    }

    private static func platformColor(_ color: SpatialDiagram.Color) -> PhysicallyBasedMaterial.Color {
        .init(red: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: 1)
    }

    private static func material(_ color: SpatialDiagram.Color) -> any RealityKit.Material {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: platformColor(color))
        material.roughness = 0.6
        material.metallic = 0.0
        if color.opacity < 1 {
            material.blending = .transparent(opacity: .init(floatLiteral: color.opacity))
        }
        return material
    }
}
