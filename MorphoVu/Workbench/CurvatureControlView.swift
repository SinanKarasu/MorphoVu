import SwiftUI

struct CurvatureControlButton: View {
    let preferences: CurvatureDisplayPreferences
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Label("Curvature", systemImage: "point.3.filled.connected.trianglepath.dotted")
        }
        .buttonStyle(.bordered)
        .tint(preferences.isEnabled ? MorphoTheme.accent : .secondary)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            CurvatureControlView(preferences: preferences)
                .frame(width: 390)
                .padding(18)
        }
        .accessibilityLabel("Curvature Control")
    }
}

private struct CurvatureControlView: View {
    let preferences: CurvatureDisplayPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Curvature Control")
                        .font(.headline)
                    Text("Color the mesh by a signed curvature field.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: enabledBinding)
                    .labelsHidden()
            }

            Divider()

            LabeledContent("Surface") {
                Picker("Surface", selection: surfaceModeBinding) {
                    ForEach(CurvatureSurfaceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 210)
            }

            if preferences.surfaceMode == .regular {
                LabeledContent("Sharp at") {
                    HStack(spacing: 10) {
                        Slider(value: sharpAngleBinding, in: 15...120, step: 5)
                            .frame(width: 140)
                        Text("\(Int(preferences.sharpAngle))°")
                            .monospacedDigit()
                            .frame(width: 36, alignment: .trailing)
                    }
                }

                Toggle("Reject isolated outliers", isOn: outlierBinding)

                Text("Regular mode neutralizes samples touching sharp edges before scaling. Raw mesh preserves Manifold’s complete discrete field.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            LabeledContent("Measure") {
                Picker("Measure", selection: quantityBinding) {
                    ForEach(CurvatureQuantity.allCases) { quantity in
                        Text(quantity.title).tag(quantity)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 190)
            }

            LabeledContent("Scale") {
                Picker("Scale", selection: scaleBinding) {
                    ForEach(CurvatureScaleMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }

            LabeledContent("Range") {
                Picker("Range", selection: rangeBinding) {
                    ForEach(CurvatureRangeMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 190)
            }

            if preferences.rangeMode == .fixed {
                LabeledContent("± Maximum") {
                    TextField("1.0", value: fixedMaximumBinding, format: .number)
                        .multilineTextAlignment(.trailing)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 110)
                }
            }

            Toggle("Show scale legend", isOn: legendBinding)

            DisclosureGroup("Colors") {
                VStack(spacing: 9) {
                    ForEach(preferences.palette.colors.indices, id: \.self) { index in
                        ColorPicker(
                            CurvaturePalette.labels.indices.contains(index)
                                ? CurvaturePalette.labels[index]
                                : "Stop \(index + 1)",
                            selection: paletteBinding(at: index),
                            supportsOpacity: false
                        )
                    }

                    Button("Restore Spectrum") {
                        preferences.resetPalette()
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.top, 10)
            }

            LinearGradient(
                stops: preferences.palette.gradientStops,
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 14)
            .clipShape(Capsule())

            Text("Purple is −max, chartreuse is zero, and red is +max.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { preferences.isEnabled },
            set: { preferences.isEnabled = $0 }
        )
    }

    private var quantityBinding: Binding<CurvatureQuantity> {
        Binding(
            get: { preferences.quantity },
            set: { preferences.quantity = $0 }
        )
    }

    private var surfaceModeBinding: Binding<CurvatureSurfaceMode> {
        Binding(
            get: { preferences.surfaceMode },
            set: { preferences.surfaceMode = $0 }
        )
    }

    private var sharpAngleBinding: Binding<Double> {
        Binding(
            get: { preferences.sharpAngle },
            set: { preferences.sharpAngle = $0 }
        )
    }

    private var outlierBinding: Binding<Bool> {
        Binding(
            get: { preferences.rejectsOutliers },
            set: { preferences.rejectsOutliers = $0 }
        )
    }

    private var scaleBinding: Binding<CurvatureScaleMode> {
        Binding(
            get: { preferences.scaleMode },
            set: { preferences.scaleMode = $0 }
        )
    }

    private var rangeBinding: Binding<CurvatureRangeMode> {
        Binding(
            get: { preferences.rangeMode },
            set: { preferences.rangeMode = $0 }
        )
    }

    private var fixedMaximumBinding: Binding<Double> {
        Binding(
            get: { preferences.fixedMaximum },
            set: { preferences.fixedMaximum = max($0, 1e-12) }
        )
    }

    private var legendBinding: Binding<Bool> {
        Binding(
            get: { preferences.showLegend },
            set: { preferences.showLegend = $0 }
        )
    }

    private func paletteBinding(at index: Int) -> Binding<Color> {
        Binding(
            get: { preferences.palette.colors[index].color },
            set: { preferences.setPaletteColor($0, at: index) }
        )
    }
}
