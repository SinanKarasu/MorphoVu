import SwiftUI

/// The App Store version for Vision Pro. It has only the finished parts; the MorphoVu
/// target also has the experiments. Shared files are listed one by one in the project,
/// so a new experiment cannot get in unnoticed.
@main
struct MorphoVuVisionApp: App {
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
        WorkbenchSpatialScenes(state: workbenchState)
        ProjectionSpatialScenes(state: projectionState)
    }
}
