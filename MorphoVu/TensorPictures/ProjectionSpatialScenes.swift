#if os(visionOS)
import SwiftUI

/// The volume and the immersive space of the Projections tab.
struct ProjectionSpatialScenes: Scene {
    let state: ProjectionLabState

    var body: some Scene {
        Window("Projections", id: ProjectionSceneID.volume) {
            ProjectionSceneView().environment(state)
                .preferredWindowClippingMargins(.all, 600)
        }
        .windowStyle(.volumetric)
        .defaultSize(width: 1, height: 0.6, depth: 1, in: .meters)
        .defaultWindowPlacement { _, context in
            // Beside the controls: in front of them it would hide them, and behind
            // them it would be hidden.
            context.windows.first.map { WindowPlacement(.trailing($0)) } ?? WindowPlacement()
        }

        ImmersiveSpace(id: ProjectionSceneID.space) {
            ProjectionSpaceView().environment(state)
        }
        .immersionStyle(selection: immersionStyle, in: .mixed, .full)
    }

    private var immersionStyle: Binding<any ImmersionStyle> {
        Binding(
            get: { state.hidesRoom ? .full : .mixed },
            set: { state.hidesRoom = $0 is FullImmersionStyle }
        )
    }
}
#endif
