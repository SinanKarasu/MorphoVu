import SwiftUI

/// The App Store version for Vision Pro and the Mac. It has only the finished parts; the MorphoVuLab
/// target also has the experiments. Shared files are listed one by one in the project,
/// so a new experiment cannot get in unnoticed.
@main
struct MorphoVuStoreApp: App {
    @State private var workbenchState = MorphoWorkbenchState()
    @State private var projectionState = ProjectionLabState()

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Workbench", systemImage: "cube.transparent") { MorphoWorkbenchRootView() }
                Tab("Projections", systemImage: "globe") { ProjectionLabView() }
            }
            .tint(MorphoTheme.accent)
            .environment(workbenchState)
            .environment(projectionState)
        }
#if os(macOS)
        .defaultSize(width: 1240, height: 820)
#endif

#if os(visionOS)
        WorkbenchSpatialScenes(state: workbenchState)
        ProjectionSpatialScenes(state: projectionState)
#endif
    }
}
