import SwiftUI
import ManifoldKit

struct MorphoWorkbenchRootView: View {
    @Environment(MorphoWorkbenchState.self) private var state
    @Environment(\.colorScheme) private var colorScheme
    @State private var mapEditor = MapEditorState()
#if os(visionOS)
    @Environment(\.openWindow) private var openWindow
#endif

    var body: some View {
#if os(macOS)
        macOSLayout
#else
        visionOSLayout
#endif
    }

    private var palette: MorphoTheme.Palette {
        MorphoTheme.palette(for: colorScheme)
    }

#if os(macOS)
    private var macOSLayout: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 300, idealWidth: 340, maxWidth: 400)

            VStack(spacing: 18) {
                scenePanel
#if !MORPHOVU_STORE
                structurePanel
                    .frame(maxHeight: 260)
#endif
            }
            .padding(18)
            .frame(minWidth: 560, minHeight: 480)
        }
        .background(shellBackground)
    }
#endif

    private var visionOSLayout: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerCard
                sceneLaunchPanel
                formulaPanel
                shapePanel
                statsPanel
#if !MORPHOVU_STORE
                structurePanel
#endif
            }
            .padding(20)
        }
        .background(shellBackground)
#if os(visionOS)
        .ornament(visibility: mapEditor.focus == nil ? .hidden : .visible,
                  attachmentAnchor: .scene(.bottom), contentAlignment: .top) {
            MapKeyboard(editor: mapEditor) { state.build(mapEditor) }
                .glassBackgroundEffect()
        }
#endif
    }

    private var shellBackground: some View {
        LinearGradient(
            colors: [palette.shellTop, palette.shellBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("MorphoVu Workbench")
                .font(.largeTitle.bold())
            Text("Choose a shape or enter a map, and see its curvature in color.")
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background(panelBackground)
    }

#if os(macOS)
    /// Scrolls, so that a small window hides nothing.
    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                formulaPanel
                shapePanel
                statsPanel
            }
            .padding(18)
        }
    }
#endif

    private var formulaPanel: some View {
        MapPanel(state: state, editor: mapEditor)
            .padding(20)
            .background(panelTintBackground)
    }

    /// A `List` has no height of its own inside a scrolling page.
    private var shapePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Shapes").font(.title3.bold())
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                ForEach(state.groupedPresets.flatMap(\.1), id: \.id) { preset in
                    let isSelected = selectedPresetBinding.wrappedValue == preset
                    Button { selectedPresetBinding.wrappedValue = preset } label: {
                        Label(preset.title, systemImage: preset.symbolName)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .tint(isSelected ? MorphoTheme.accent : nil)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .help(preset.summary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(panelTintBackground)
    }

    private var scenePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(state.shape.title) Scene")
                        .font(.title3.bold())
                    Text("Drag to orbit and use the mouse wheel to zoom.")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer()

                MeshControlButton(state: state)
                CurvatureControlButton(preferences: state.curvaturePreferences)
                buildStatusBadge
            }

            MorphoSceneRenderView(state: state)
                .frame(minHeight: 240)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .padding(22)
        .background(panelBackground)
    }

    private var sceneLaunchPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scene Window")
                .font(.title3.bold())
            Text("The solid opens in its own window, which you can walk around.")
                .foregroundStyle(palette.secondaryInk)

#if os(visionOS)
            HStack {
                MeshControlButton(state: state)
                CurvatureControlButton(preferences: state.curvaturePreferences)
            }

            Button {
                openWindow(id: MorphoSceneWindowID.scene3D)
            } label: {
                Label("Open 3-D Scene", systemImage: "visionpro")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(MorphoTheme.accent)
#else
            Text("The shared scene window is only used on visionOS. On macOS the scene stays docked in the workbench.")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)
#endif
        }
        .padding(20)
        .background(panelBackground)
    }

    private var statsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mesh Stats")
                .font(.title3.bold())

            statRow("Shape", value: state.shape.title)
            statRow("Source Vertices", value: "\(state.solid.vertexCount)")
            statRow("Source Triangles", value: "\(state.solid.triangleCount)")
            statRow("Analyzed Vertices", value: countText(state.meshData?.vertexCount))
            statRow("Analyzed Triangles", value: countText(state.meshData?.triangleCount))
            statRow("Volume", value: String(format: "%.4f", state.solid.volume))
            statRow("Surface", value: String(format: "%.4f", state.solid.surfaceArea))
            statRow("Valid", value: state.solid.isValid ? "Yes" : "No")
            statRow("Revision", value: "\(state.buildRevision)")

            if let lastError = state.lastError {
                Divider()
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(panelBackground)
    }

    private var structurePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Shared Structure")
                .font(.title3.bold())
            Text("A summary of the shape and its mesh, for use by other tools.")
                .foregroundStyle(palette.secondaryInk)

            ScrollView {
                Text(state.contractText)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(palette.outputInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
            }
            .frame(minHeight: 100)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(palette.outputPanel)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(panelBackground)
    }

    private var buildStatusBadge: some View {
        Text(state.isBuilding ? "Building" : "Ready")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(state.isBuilding ? Color.orange : MorphoTheme.accent)
            )
    }

    private var selectedPresetBinding: Binding<MorphoPreset?> {
        Binding(
            get: { state.requestedFormula == nil ? state.selectedPreset : nil },
            set: { newValue in
                if let newValue {
                    state.selectedPreset = newValue
                }
            }
        )
    }

    private func statRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(palette.secondaryInk)
            Spacer()
            Text(value)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(palette.ink)
        }
    }

    private func countText(_ value: Int?) -> String {
        value.map(String.init) ?? "—"
    }

    private var panelBackground: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(palette.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(palette.panelStroke, lineWidth: 1)
            )
            .shadow(color: palette.shadow, radius: 14, y: 8)
    }

    private var panelTintBackground: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(palette.panelTint)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(palette.panelTintStroke, lineWidth: 1)
            )
            .shadow(color: palette.shadow, radius: 10, y: 5)
    }
}
