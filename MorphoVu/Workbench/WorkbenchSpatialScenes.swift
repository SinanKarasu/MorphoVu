import SwiftUI

enum MorphoSceneWindowID {
    static let scene3D = "scene3d"
}

#if os(visionOS)
/// The volume that shows the Workbench solid.
struct WorkbenchSpatialScenes: Scene {
    let state: MorphoWorkbenchState

    var body: some Scene {
        Window("3-D Scene", id: MorphoSceneWindowID.scene3D) {
            MorphoSceneRenderView(state: state)
                // Otherwise a solid that is moved by hand is cut off where the volume ends.
                .preferredWindowClippingMargins(.all, 600)
        }
        .windowStyle(.volumetric)
        .defaultSize(width: 0.75, height: 0.75, depth: 0.75, in: .meters)
        .defaultWindowPlacement { _, context in
            context.windows.first.map { WindowPlacement(.trailing($0)) } ?? WindowPlacement()
        }
    }
}
#endif
