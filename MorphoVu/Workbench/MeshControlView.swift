import SwiftUI
import ManifoldKit

struct MeshControlButton: View {
    let state: MorphoWorkbenchState
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Label("Mesh", systemImage: "square.3.layers.3d")
        }
        .buttonStyle(.bordered)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            MeshControlView(state: state)
                .frame(width: 420)
                .padding(18)
        }
        .accessibilityLabel("Mesh Control")
    }
}

private struct MeshControlView: View {
    let state: MorphoWorkbenchState
    @State private var showsAdvancedRefinement = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mesh Control")
                        .font(.headline)
                    Text("Choose source detail, then refine the mesh before analysis.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if state.isBuilding {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Rebuilding mesh")
                }
            }

            Divider()

            LabeledContent("Resolution") {
                Picker("Resolution", selection: resolutionBinding) {
                    ForEach(MorphoMeshResolution.allCases) { resolution in
                        Text(resolution.title).tag(resolution)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 260)
            }

            Text(state.meshResolution.summary)
                .font(.caption2)
                .foregroundStyle(.secondary)

            if state.requestedFormula == nil, state.selectedPreset == .cube {
                Label("Cube source topology is fixed; the setting is retained for other shapes.", systemImage: "info.circle")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            meshCounts

            Divider()

            DisclosureGroup(isExpanded: $showsAdvancedRefinement) {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Refinement", selection: refinementBinding) {
                        ForEach(CurvatureRefinementLevel.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)

                    Text(state.curvatureRefinement.detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Text("Refines the surface before curvature is evaluated—because the best time to fix an undersampled mesh is before it knows it has a problem.")
                        .font(.caption2)
                        .italic()
                        .foregroundStyle(.secondary)

                    Label("Adaptive lookahead is the next step: probe once, refine where needed, then evaluate again.", systemImage: "binoculars")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 12)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Anticipatory Refinement")
                    Text("Advanced · \(state.curvatureRefinement.title)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var meshCounts: some View {
        Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 6) {
            GridRow {
                Text("")
                Text("Vertices")
                Text("Triangles")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            GridRow {
                Text("Source")
                    .foregroundStyle(.secondary)
                    .gridColumnAlignment(.leading)
                count(state.solid.vertexCount)
                count(state.solid.triangleCount)
            }

            GridRow {
                Text("Analyzed")
                    .foregroundStyle(.secondary)
                count(state.meshData?.vertexCount)
                count(state.meshData?.triangleCount)
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var resolutionBinding: Binding<MorphoMeshResolution> {
        Binding(
            get: { state.meshResolution },
            set: { state.meshResolution = $0 }
        )
    }

    private var refinementBinding: Binding<CurvatureRefinementLevel> {
        Binding(
            get: { state.curvatureRefinement },
            set: { state.curvatureRefinement = $0 }
        )
    }

    private func count(_ value: Int?) -> some View {
        Text(value.map { $0.formatted() } ?? "—")
            .monospacedDigit()
    }
}
