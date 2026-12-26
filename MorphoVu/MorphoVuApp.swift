//
//  MorphoVuApp.swift
//  MorphoVu
//
//  Created by Sinan Karasu on 3/30/26.
//

import SwiftUI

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
        WorkbenchSpatialScenes(state: workbenchState)
        ProjectionSpatialScenes(state: projectionState)
#endif
    }
}
