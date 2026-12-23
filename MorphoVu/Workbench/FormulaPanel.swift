import SwiftUI

/// Entry form for a solid described by a surface formula and a thickness.
struct FormulaPanel: View {
    let state: MorphoWorkbenchState
    @State private var draft = FormulaExample.saddle.draft
    @State private var inputError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Formula")
                    .font(.title3.bold())
                Spacer()
                Menu("Examples") {
                    ForEach(FormulaExample.allCases) { example in
                        Button(example.title) {
                            draft = example.draft
                            build()
                        }
                    }
                }
                .fixedSize()
            }

            TextField("x^2 - y^2 or [cos(u), sin(u), v]", text: $draft.formula, axis: .vertical)
                .font(.system(.body, design: .monospaced))
                .lineLimit(1...4)
                .accessibilityLabel("Surface formula")

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                rangeRow(parameterNames.0, from: $draft.firstFrom, to: $draft.firstTo)
                rangeRow(parameterNames.1, from: $draft.secondFrom, to: $draft.secondTo)
                GridRow {
                    Text("Thickness")
                    TextField("Thickness", text: $draft.thickness)
                        .gridCellColumns(3)
                }
            }
            .font(.callout)

            Button("Build Solid", action: build)
                .buttonStyle(.borderedProminent)
                .tint(MorphoTheme.accent)
                .keyboardShortcut(.return, modifiers: .command)

            if let message = inputError ?? (state.requestedFormula == nil ? nil : state.lastError) {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .textFieldStyle(.roundedBorder)
        .onSubmit(build)
    }

    private var parameterNames: (String, String) {
        draft.formula.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("[") ? ("u", "v") : ("x", "y")
    }

    private func rangeRow(_ name: String, from: Binding<String>, to: Binding<String>) -> some View {
        GridRow {
            Text(name).font(.system(.callout, design: .monospaced))
            TextField("From", text: from).accessibilityLabel("\(name) from")
            Text("to")
            TextField("To", text: to).accessibilityLabel("\(name) to")
        }
    }

    private func build() {
        do {
            let input = try draft.input()
            inputError = nil
            state.build(input)
        } catch {
            inputError = error.localizedDescription
        }
    }
}

struct FormulaDraft {
    var formula: String
    var firstFrom: String
    var firstTo: String
    var secondFrom: String
    var secondTo: String
    var thickness: String

    func input() throws -> FormulaSolidInput {
        try FormulaSolidInput(
            formula: formula,
            first: (firstFrom, firstTo),
            second: (secondFrom, secondTo),
            thickness: thickness
        )
    }
}

enum FormulaExample: String, CaseIterable, Identifiable {
    case saddle, ripple, torus, helicoid

    var id: String { rawValue }
    var title: String { self == .torus ? "Torus Shell" : rawValue.capitalized }

    var draft: FormulaDraft {
        switch self {
        case .saddle:
            FormulaDraft(formula: "x^2 - y^2", firstFrom: "-0.8", firstTo: "0.8",
                         secondFrom: "-0.8", secondTo: "0.8", thickness: "0.08")
        case .ripple:
            FormulaDraft(formula: "0.1*cos(6*(x^2 + y^2))", firstFrom: "-1", firstTo: "1",
                         secondFrom: "-1", secondTo: "1", thickness: "0.04")
        case .torus:
            FormulaDraft(formula: "[(0.8 + 0.3*cos(v))*cos(u), (0.8 + 0.3*cos(v))*sin(u), 0.3*sin(v)]",
                         firstFrom: "0", firstTo: "2*pi", secondFrom: "0", secondTo: "2*pi", thickness: "0.06")
        case .helicoid:
            FormulaDraft(formula: "[u*cos(v), u*sin(v), 0.25*v]", firstFrom: "-0.8", firstTo: "0.8",
                         secondFrom: "-pi", secondTo: "pi", thickness: "0.06")
        }
    }
}
