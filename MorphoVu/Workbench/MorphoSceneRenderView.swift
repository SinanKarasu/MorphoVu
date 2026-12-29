import CoreGraphics
import Metal
import RealityKit
import SwiftUI
import ManifoldKit
import simd
import SpatialInputRealityKit
import SpatialInput

struct MorphoSceneRenderView: View {
    let state: MorphoWorkbenchState
    var showsProgress: Bool = true
    @Environment(\.colorScheme) private var colorScheme

    @State private var probe = SpatialProbeController()
#if os(visionOS)
    @State private var nativeManipulation = true
#else
    @State private var nativeManipulation = false
#endif
    @GestureState private var orbitActive = false
    @State private var yaw: Float = 0.35
    @State private var pitch: Float = 0.28
    @State private var distance: Float = 4.1
    @State private var dragStartOrbit: OrbitState?
    @State private var sceneController = MorphoSceneController()
#if os(visionOS)
    /// The vertex nearest to the last tap.
    @State private var markedVertex: Int?
#endif

    private var palette: MorphoTheme.Palette {
        MorphoTheme.palette(for: colorScheme)
    }

    var body: some View {
        RealityView { content in
#if !os(visionOS)
            content.camera = .virtual
#endif
            setupScene(content: content)
            await probe.start(in: sceneController.pivotEntity, content: content)
        } update: { _ in
            syncMesh()
            syncCamera()
        }
        .onAppear {
            syncMesh()
            syncCamera()
        }
        .onChange(of: state.buildRevision) { _, _ in
            syncMesh()
        }
        .onChange(of: state.curvaturePreferences.revision) { _, _ in
            syncMesh()
        }
        .gesture(orbitGesture, including: nativeManipulation ? .none : .all)
        .onChange(of: orbitActive) { _, active in if !active { dragStartOrbit = nil } }
        .onDisappear { probe.stop() }
        .onChange(of: nativeManipulation) { _, _ in syncManipulation() }
#if os(visionOS)
        .simultaneousGesture(SpatialTapGesture().targetedToAnyEntity().onEnded { value in
            mark(value.convert(value.location3D, from: .local, to: sceneController.modelEntity))
        })
        .ornament(attachmentAnchor: .scene(.bottomFront)) { volumeControls }
#else
#if os(macOS)
        .onScrollWheel { event in
            adjustDistance(by: Float(event.deltaY) * 0.08)
        }
#endif
        .background(sceneBackground)
        .overlay(alignment: .topTrailing) {
            if showsProgress && state.isBuilding {
                ProgressView()
                    .padding(10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding()
            }
        }
        .overlay(alignment: .bottom) { legend.padding(16) }
#endif
    }

    @ViewBuilder
    private var legend: some View {
        if state.curvaturePreferences.isEnabled,
           state.curvaturePreferences.showLegend,
           state.curvatureField != nil {
            CurvatureLegend(
                palette: state.curvaturePreferences.palette,
                quantity: state.curvaturePreferences.quantity,
                maximumMagnitude: curvatureMaximum
            )
        }
    }

#if os(visionOS)
    private var volumeControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                Text(state.shape.title).font(.headline)
                Toggle("Grab", systemImage: "hand.pinch", isOn: $nativeManipulation)
                    .toggleStyle(.button)
                Button("Put Back", systemImage: "arrow.counterclockwise", action: putBack)
                if state.isBuilding { ProgressView() }
            }
            .fixedSize()
            markedPoint
            legend
            // Of no interest without a stylus.
            if probe.accessory.latestSample != nil || probe.selectedPoint != nil {
                SpatialProbeReadout(probe)
            }
        }
        .padding(16)
        .glassBackgroundEffect()
    }

    @ViewBuilder
    private var markedPoint: some View {
        if let markedVertex, let mesh = state.meshData, mesh.positions.indices.contains(markedVertex) {
            let point = mesh.positions[markedVertex]
            VStack(spacing: 4) {
                Text(String(format: "(%.3f, %.3f, %.3f)", point.x, point.y, point.z))
                if let field = state.curvatureField, field.gaussian.indices.contains(markedVertex) {
                    Text(String(format: "Gaussian %.3f   Mean %.3f", field.gaussian[markedVertex], field.mean[markedVertex]))
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout.monospacedDigit())
        } else {
            Text("Pinch and drag to move or turn it. Both hands resize it.\nTap a point to read its curvature.")
                .multilineTextAlignment(.center)
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    /// Marks the vertex next to a point in the model's own coordinates.
    private func mark(_ point: SIMD3<Float>) {
        guard let positions = state.meshData?.positions,
              let nearest = positions.indices.min(by: {
                  simd_distance_squared(positions[$0], point) < simd_distance_squared(positions[$1], point)
              }) else { return }
        markedVertex = nearest
        let marker = sceneController.marker
        marker.position = positions[nearest]
        // The same size in the room, whatever the scale of the model.
        marker.scale = SIMD3(repeating: 1 / max(sceneController.modelEntity.scale.x, 1e-6))
        sceneController.modelEntity.addChild(marker)
    }

    private func unmark() {
        markedVertex = nil
        sceneController.marker.removeFromParent()
    }

    private func putBack() {
        guard let positions = state.meshData?.positions, let home = fittedTransform(positions) else { return }
        sceneController.modelEntity.move(to: home, relativeTo: sceneController.pivotEntity, duration: 0.4)
    }

    /// Hands and taps have to meet the surface itself, not a box around it: a torus can
    /// then be taken by its ring, and a tap goes through the hole.
    private func makeSurfaceTouchable(revision: Int) {
        guard let mesh = sceneController.modelEntity.model?.mesh else { return }
        Task {
            guard let shape = try? await ShapeResource.generateStaticMesh(from: mesh),
                  state.buildRevision == revision else { return }
            sceneController.modelEntity.components.set(CollisionComponent(shapes: [shape]))
        }
    }

    /// Centers a new solid in the volume and scales it to fit. The model is scaled and
    /// not the pivot, which also carries the anchors of a tracked stylus.
    private func fitToVolume(_ positions: [SIMD3<Float>]) {
        if let home = fittedTransform(positions) { sceneController.modelEntity.transform = home }
    }

    private func fittedTransform(_ positions: [SIMD3<Float>]) -> Transform? {
        guard let first = positions.first else { return nil }
        let (low, high) = positions.reduce((first, first)) { (simd_min($0.0, $1), simd_max($0.1, $1)) }
        let center = (low + high) / 2
        let radius = positions.reduce(Float(0)) { max($0, simd_distance($1, center)) }
        let scale = radius > 0 ? 0.28 / radius : 1
        return Transform(scale: SIMD3(repeating: scale), translation: -scale * center)
    }
#endif

    private var orbitGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($orbitActive) { _, active, _ in active = true }
            .onChanged { value in
                if dragStartOrbit == nil {
                    dragStartOrbit = OrbitState(yaw: yaw, pitch: pitch)
                }
                guard let dragStartOrbit else { return }
                yaw = dragStartOrbit.yaw + Float(value.translation.width) * 0.008
                pitch = dragStartOrbit.pitch + Float(value.translation.height) * 0.008
                pitch = max(-Float.pi / 2 + 0.08, min(Float.pi / 2 - 0.08, pitch))
                syncCamera()
            }
            .onEnded { _ in
                dragStartOrbit = nil
            }
    }

    private var sceneBackground: some View {
        LinearGradient(
            colors: [
                palette.sceneTop,
                palette.sceneBottom
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func setupScene(content: some RealityViewContentProtocol) {
        guard !sceneController.isAttached else { return }
        content.add(makeAmbientLight())
        content.add(makeDirectionalLight())
        content.add(makeFillLight())
        content.add(sceneController.pivotEntity)
        sceneController.isAttached = true
        syncMesh()
        syncCamera()
    }

    @MainActor
    private func syncMesh() {
        let curvatureRevision = state.curvaturePreferences.revision
        guard sceneController.renderedRevision != state.buildRevision ||
                sceneController.renderedCurvatureRevision != curvatureRevision else { return }
        guard let mesh = state.meshData, !mesh.isEmpty else { return }

        let preferences = state.curvaturePreferences
        let curvatureMapping: CurvatureMapping?
        if preferences.isEnabled, let field = state.curvatureField {
            curvatureMapping = CurvatureMapping.make(
                values: field.values(for: preferences.quantity),
                maxDihedralAngles: field.maxDihedralAngles,
                surfaceMode: preferences.surfaceMode,
                sharpAngle: preferences.sharpAngle,
                rejectsOutliers: preferences.rejectsOutliers,
                scaleMode: preferences.scaleMode,
                rangeMode: preferences.rangeMode,
                fixedMaximum: preferences.fixedMaximum
            )
        } else {
            curvatureMapping = nil
        }

        guard let meshResource = try? makeMeshResource(from: mesh, curvatureMapping: curvatureMapping),
              let material = try? makeMaterial(
                curvaturePalette: curvatureMapping == nil ? nil : preferences.palette
              ) else { return }

        sceneController.modelEntity.model = ModelComponent(
            mesh: meshResource,
            materials: [material]
        )

#if os(visionOS)
        let isNew = sceneController.renderedRevision != state.buildRevision
        if isNew {
            fitToVolume(mesh.positions)
            unmark()
        }
#endif
        probe.surface = .init(positions: mesh.positions, indices: mesh.indices)
        probe.model = sceneController.modelEntity
        syncManipulation()
#if os(visionOS)
        if isNew { makeSurfaceTouchable(revision: state.buildRevision) }
#endif
        sceneController.renderedRevision = state.buildRevision
        sceneController.renderedCurvatureRevision = curvatureRevision
    }

    private func syncManipulation() {
        probe.setManipulationEnabled(nativeManipulation)
#if os(visionOS)
        // The default returns the model to its place when it is let go.
        sceneController.modelEntity.components[ManipulationComponent.self]?.releaseBehavior = .stay
#endif
    }

    @MainActor
    private func syncCamera() {
        let rotX = simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0))
        let rotY = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0))
        sceneController.pivotEntity.orientation = rotY * rotX
#if !os(visionOS)
        // The virtual camera is at the origin. A volume is looked into from outside.
        sceneController.pivotEntity.position = SIMD3(0, 0, -distance)
#endif
    }

    private func adjustDistance(by delta: Float) {
        distance = max(1.4, min(14.0, distance - delta))
        syncCamera()
    }

    private var curvatureMaximum: Float {
        guard let field = state.curvatureField else { return 1 }
        let preferences = state.curvaturePreferences
        let values = CurvatureMapping.preparedValues(
            values: field.values(for: preferences.quantity),
            maxDihedralAngles: field.maxDihedralAngles,
            surfaceMode: preferences.surfaceMode,
            sharpAngle: preferences.sharpAngle,
            rejectsOutliers: preferences.rejectsOutliers
        )
        return CurvatureMapping.displayMaximum(
            values: values,
            rangeMode: preferences.rangeMode,
            fixedMaximum: preferences.fixedMaximum
        )
    }
}

@MainActor
private final class MorphoSceneController {
    let pivotEntity = Entity()
    let modelEntity = ModelEntity()
    let marker = ModelEntity(mesh: .generateSphere(radius: 0.005), materials: [UnlitMaterial(color: .white)])
    var isAttached = false
    var renderedRevision = -1
    var renderedCurvatureRevision = -1

    init() {
        pivotEntity.addChild(modelEntity)
    }
}

private struct OrbitState {
    let yaw: Float
    let pitch: Float
}

private func makeMeshResource(
    from mesh: MeshData,
    curvatureMapping: CurvatureMapping?
) throws -> MeshResource {
    var descriptor = MeshDescriptor(name: "morphovu.manifold")
    descriptor.positions = MeshBuffer(mesh.positions)
    if !mesh.normals.isEmpty {
        descriptor.normals = MeshBuffer(mesh.normals)
    }
    if let curvatureMapping,
       curvatureMapping.textureCoordinates.count == mesh.positions.count {
        descriptor.textureCoordinates = MeshBuffer(curvatureMapping.textureCoordinates)
    }
    descriptor.primitives = .triangles(mesh.indices)
    return try MeshResource.generate(from: [descriptor])
}

@MainActor
private func makeMaterial(curvaturePalette: CurvaturePalette?) throws -> RealityKit.Material {
    var material = PhysicallyBasedMaterial()
    if let curvaturePalette {
        let image = try makeGradientImage(palette: curvaturePalette)
        let texture = try TextureResource(
            image: image,
            withName: "morphovu.curvature-gradient",
            options: .init(semantic: .color, mipmapsMode: .none)
        )
        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        let textureParameter = PhysicallyBasedMaterial.Texture(
            texture,
            sampler: .init(samplerDescriptor)
        )
#if os(macOS)
        material.baseColor = .init(tint: .white, texture: textureParameter)
#else
        material.baseColor = .init(tint: .white, texture: textureParameter)
#endif
        material.roughness = .init(floatLiteral: 0.46)
        material.metallic = .init(floatLiteral: 0)
        return material
    }

#if os(macOS)
    let tint = NSColor(red: 0.39, green: 0.68, blue: 0.98, alpha: 1.0)
#else
    let tint = UIColor(red: 0.39, green: 0.68, blue: 0.98, alpha: 1.0)
#endif
    material.baseColor = .init(tint: tint)
    material.roughness = .init(floatLiteral: 0.28)
    material.metallic = .init(floatLiteral: 0.08)
    return material
}

private enum GradientImageError: Error {
    case unavailable
}

private func makeGradientImage(palette: CurvaturePalette) throws -> CGImage {
    let width = 256
    let height = 2
    var pixels = [UInt8]()
    pixels.reserveCapacity(width * height * 4)

    for _ in 0..<height {
        for column in 0..<width {
            let color = palette.color(at: Double(column) / Double(width - 1))
            pixels.append(UInt8((min(1, max(0, color.red)) * 255).rounded()))
            pixels.append(UInt8((min(1, max(0, color.green)) * 255).rounded()))
            pixels.append(UInt8((min(1, max(0, color.blue)) * 255).rounded()))
            pixels.append(UInt8((min(1, max(0, color.alpha)) * 255).rounded()))
        }
    }

    guard let provider = CGDataProvider(data: Data(pixels) as CFData),
          let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
          ) else {
        throw GradientImageError.unavailable
    }
    return image
}

private struct CurvatureLegend: View {
    let palette: CurvaturePalette
    let quantity: CurvatureQuantity
    let maximumMagnitude: Float

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 10) {
                Text(quantity.title)
                    .font(.caption.weight(.semibold))
                Text(quantity.unit)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }

            LinearGradient(
                stops: palette.gradientStops,
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 280, height: 12)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.45), lineWidth: 0.5))

            HStack {
                Text("−\(formattedMaximum)")
                Spacer()
                Text("0")
                Spacer()
                Text("+\(formattedMaximum)")
            }
            .font(.caption2.monospacedDigit())
            .frame(width: 280)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var formattedMaximum: String {
        String(format: "%.3g", maximumMagnitude)
    }
}

private func makeDirectionalLight() -> Entity {
    let light = Entity()
    var component = DirectionalLightComponent()
    component.color = .white
    component.intensity = 3200
    light.components.set(component)
    light.look(at: .zero, from: SIMD3(3.2, 5.2, 4.1), relativeTo: nil)
    return light
}

private func makeAmbientLight() -> Entity {
    let light = Entity()
    var component = DirectionalLightComponent()
    component.color = .init(red: 0.66, green: 0.76, blue: 0.96, alpha: 1.0)
    component.intensity = 480
    light.components.set(component)
    light.look(at: .zero, from: SIMD3(-2.4, -1.2, -3.4), relativeTo: nil)
    return light
}

private func makeFillLight() -> Entity {
    let light = Entity()
    var component = DirectionalLightComponent()
    component.color = .init(red: 1.0, green: 0.86, blue: 0.72, alpha: 1.0)
    component.intensity = 720
    light.components.set(component)
    light.look(at: .zero, from: SIMD3(-3.0, 2.2, 2.6), relativeTo: nil)
    return light
}

#if os(macOS)
import AppKit

private extension View {
    func onScrollWheel(perform action: @escaping (NSEvent) -> Void) -> some View {
        background(ScrollWheelReader(action: action))
    }
}

private struct ScrollWheelReader: NSViewRepresentable {
    let action: (NSEvent) -> Void

    func makeNSView(context: Context) -> ScrollCaptureView {
        ScrollCaptureView(action: action)
    }

    func updateNSView(_ nsView: ScrollCaptureView, context: Context) {
        nsView.action = action
    }

    final class ScrollCaptureView: NSView {
        var action: (NSEvent) -> Void
        private var monitor: Any?

        init(action: @escaping (NSEvent) -> Void) {
            self.action = action
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                    guard let self, event.window === self.window else { return event }
                    self.action(event)
                    return event
                }
            } else {
                removeMonitor()
            }
        }

        private func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            removeMonitor()
        }
    }
}
#endif
