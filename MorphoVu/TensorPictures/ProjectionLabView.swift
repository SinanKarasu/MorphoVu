import RealityKit
import SwiftUI

/// Unrolls a sphere into the plane and shows what that does to small circles.
struct ProjectionLabView: View {
    @Environment(ProjectionLabState.self) private var state
#if os(visionOS)
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    @State private var spaceProblem: String?
#elseif os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isNarrow: Bool { sizeClass == .compact }
#else
    private let isNarrow = false
#endif

    var body: some View {
#if os(visionOS)
        // The picture belongs in space, so the window holds only the controls.
        controls
            .frame(maxWidth: 620)
            .padding(32)
#else
        if isNarrow {
            VStack(spacing: 0) {
                ProjectionSceneView()
                controls.padding(20)
            }
        } else {
            HStack(spacing: 0) {
                ProjectionSceneView().frame(minWidth: 420)
                controls.frame(width: 320).padding(20)
            }
        }
#endif
    }

    private var controls: some View {
        @Bindable var state = state
        return VStack(alignment: .leading, spacing: 18) {
            Text("Projections of a Sphere").font(.title2.weight(.semibold))

            VStack(alignment: .leading, spacing: 6) {
                Picker("Projection", selection: $state.projection) {
                    ForEach(SphereProjection.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(state.projection.summary).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Sphere").font(.callout)
                    Slider(value: $state.flatness, in: 0...1) { editing in if editing { state.stop() } }
                        .accessibilityLabel("Flatness")
                    Text("Plane").font(.callout)
                }
                Button(state.isPlaying ? "Stop" : "Unroll",
                       systemImage: state.isPlaying ? "stop.fill" : "play.fill") { state.togglePlayback() }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Marked circle: \(state.probeDegrees, specifier: "%.0f")° from the point of contact")
                    .font(.callout)
                Slider(value: $state.probeDegrees, in: 0...110).accessibilityLabel("Position of the marked circle")
                if let stretch = state.stretch {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                        row("Longest stretch", stretch.largest)
                        row("Shortest stretch", stretch.smallest)
                        row("Area", stretch.area)
                    }
                    .font(.callout)
                }
            }
#if os(visionOS)
            Divider()
            spaces
#endif
            Spacer(minLength: 0)
        }
    }

    private func row(_ title: String, _ factor: Double) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text("×\(factor, specifier: "%.3f")").monospacedDigit()
        }
    }

#if os(visionOS)
    private var spaces: some View {
        @Bindable var state = state
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button("Open the Model", systemImage: "cube.transparent") {
                    openWindow(id: ProjectionSceneID.volume)
                }
                Button(state.isImmersed ? "Leave the Map" : "Stand on the Map", systemImage: "figure.stand") {
                    Task { await toggleSpace() }
                }
            }
            Toggle("Hide the room", isOn: $state.hidesRoom).disabled(!state.isImmersed)
            if let spaceProblem { Text(spaceProblem).font(.callout).foregroundStyle(.red) }
        }
    }

    private func toggleSpace() async {
        spaceProblem = nil
        if state.isImmersed {
            await dismissImmersiveSpace()
            return
        }
        switch await openImmersiveSpace(id: ProjectionSceneID.space) {
        case .opened, .userCancelled: break
        default: spaceProblem = "The immersive space could not be opened."
        }
    }
#endif
}

enum ProjectionSceneID {
    static let volume = "projection-volume"
    static let space = "projection-space"
}

/// Light for a picture that gets none from a real room.
@MainActor
private func makeStudioLights() -> Entity {
    let lights = Entity()
    for (direction, intensity) in [(SIMD3<Float>(3, 5, 4), Float(1500)), ([-3, 2, 3], 700), ([0, -4, -3], 500)] {
        let light = DirectionalLight()
        light.light.intensity = intensity
        light.look(at: .zero, from: direction, relativeTo: nil)
        lights.addChild(light)
    }
    return lights
}

/// The picture itself. On the Mac and iPad, drag to turn it.
struct ProjectionSceneView: View {
    @Environment(ProjectionLabState.self) private var state
    @State private var picture = SpatialDiagramEntity()
    @State private var yaw: Float = 0.3
    @State private var pitch: Float = 0.55
    @State private var dragStart: (yaw: Float, pitch: Float)?

    var body: some View {
        let diagram = state.diagram
        RealityView { content in
#if os(visionOS)
            // A volume 1 m wide, usually at eye level: tilted toward the viewer, because
            // the plane would otherwise be seen edge-on.
            picture.root.scale = SIMD3(repeating: Float(0.48 / SphereProjectionPicture.largestRadius))
            picture.root.orientation = simd_quatf(angle: .pi / 6, axis: [1, 0, 0])
            picture.root.position = [0, -0.04, -0.04]
#else
            content.camera = .virtual
            content.add(makeStudioLights())
            turn()
#endif
            content.add(picture.root)
            try? picture.show(diagram)
        } update: { _ in
            try? picture.show(diagram)
#if !os(visionOS)
            turn()
#endif
        }
#if !os(visionOS)
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { value in
                let start = dragStart ?? (yaw, pitch)
                dragStart = start
                yaw = start.yaw + Float(value.translation.width) * 0.008
                pitch = min(1.5, max(-1.5, start.pitch + Float(value.translation.height) * 0.008))
            }
            .onEnded { _ in dragStart = nil })
        .background(LinearGradient(colors: [Color(red: 0.03, green: 0.05, blue: 0.09),
                                            Color(red: 0.07, green: 0.10, blue: 0.16)],
                                   startPoint: .top, endPoint: .bottom))
#endif
    }

#if !os(visionOS)
    /// The virtual camera stays at the origin and looks along -z.
    private func turn() {
        picture.root.orientation = simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: yaw, axis: [0, 1, 0])
        picture.root.position = [0, -0.6, -7.5]
    }
#endif
}

#if os(visionOS)
/// The sphere stands on the floor, 2 m high, and unrolls until the viewer stands on
/// the map.
struct ProjectionSpaceView: View {
    @Environment(ProjectionLabState.self) private var state
    @State private var picture = SpatialDiagramEntity()
    @State private var lights = makeStudioLights()

    var body: some View {
        let diagram = state.diagram
        let hidesRoom = state.hidesRoom
        RealityView { content in
            // In a space the origin is on the floor at the viewer's feet. Just above
            // it, so that the plane does not flicker against the real floor.
            // To the left, so that the sphere does not hide the controls.
            picture.root.position = [-1.9, 0.02, -2]
            content.add(picture.root)
            lights.isEnabled = hidesRoom
            content.add(lights)
            try? picture.show(diagram)
        } update: { _ in
            lights.isEnabled = hidesRoom
            try? picture.show(diagram)
        }
        .onAppear { state.isImmersed = true }
        .onDisappear { state.isImmersed = false }
    }
}
#endif
