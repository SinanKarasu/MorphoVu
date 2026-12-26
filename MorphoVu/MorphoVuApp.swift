//
//  MorphoVuApp.swift
//  MorphoVu
//
//  Created by Sinan Karasu on 3/30/26.
//

import SwiftUI

enum MorphoSceneWindowID {
    static let scene3D = "scene3d"
}

@main
struct MorphoVuApp: App {
    @State private var workbenchState = MorphoWorkbenchState()
    @State private var projectionState = ProjectionLabState()

    init() {
        MathFunctionRegistry.prepareForLaunch()
    }

    var body: some Scene {
        WindowGroup("MorphoVu") {
            ContentView()
                .environment(workbenchState)
                .environment(projectionState)
        }
#if os(macOS)
        .defaultSize(width: 1240, height: 820)
#endif

#if os(visionOS)
        WindowGroup("3-D Scene", id: MorphoSceneWindowID.scene3D) {
            MorphoSceneWindowView()
                .environment(workbenchState)
        }
        .windowStyle(.volumetric)
        .defaultSize(width: 0.75, height: 0.75, depth: 0.75, in: .meters)

        Window("Projections", id: ProjectionSceneID.volume) {
            ProjectionSceneView()
                .environment(projectionState)
        }
        .windowStyle(.volumetric)
        .defaultSize(width: 1, height: 0.6, depth: 1, in: .meters)
        .defaultWindowPlacement { _, context in
            // Beside the controls: in front of them it would hide them, and behind
            // them it would be hidden.
            context.windows.first.map { WindowPlacement(.trailing($0)) } ?? WindowPlacement()
        }

        ImmersiveSpace(id: ProjectionSceneID.space) {
            ProjectionSpaceView()
                .environment(projectionState)
        }
        .immersionStyle(selection: immersionStyle, in: .mixed, .full)
#endif
    }

#if os(visionOS)
    private var immersionStyle: Binding<any ImmersionStyle> {
        Binding(
            get: { projectionState.hidesRoom ? .full : .mixed },
            set: { projectionState.hidesRoom = $0 is FullImmersionStyle }
        )
    }
#endif
}
