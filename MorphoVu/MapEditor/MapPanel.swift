import MathInputCore
import SwiftUI

/// Entry form for a map F: S → E³, where S is a surface with one chart. The picture is
/// the image of F, given a thickness.
struct MapPanel: View {
    let state: MorphoWorkbenchState
    @Bindable var editor: MapEditorState
    @FocusState private var hasKeyboard: Bool
    @State private var showsProgram = false

#if os(visionOS)
    private let size: CGFloat = 24
#else
    private let size: CGFloat = 15
#endif

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Map").font(.title3.bold())
                Text("F : S → E³").font(.system(size: size, design: .serif)).foregroundStyle(.secondary)
                Spacer()
                Menu("Examples") {
                    ForEach(MapExample.allCases) { example in
                        Button(example.title) {
                            editor.show(example)
                            build()
                        }
                    }
                }
                .fixedSize()
            }

            Picker("Coordinates on S", selection: $editor.coordinates) {
                ForEach(MapCoordinates.allCases) { Text($0.names.joined(separator: ", ")).tag($0) }
            }
            .pickerStyle(.menu)
            .fixedSize()

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                rangeRow(0, .firstFrom, .firstTo)
                rangeRow(1, .secondFrom, .secondTo)
            }

            Text("F(\(editor.coordinates.names.joined(separator: ", "))) =")
                .font(.system(size: size, design: .serif)).italic()
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                ForEach([MapField.x, .y, .z], id: \.self) { field in
                    GridRow {
                        label(editor.name(field))
                        box(field)
                    }
                }
                GridRow {
                    Text("Thickness").font(.callout).fixedSize()
                    box(.thickness)
                }
            }

#if !os(visionOS)
            // On Vision Pro it floats below the window instead.
            MapKeyboard(editor: editor, build: build)
#else
            HStack {
                Button("Build", systemImage: "hammer", action: build).buttonStyle(.borderedProminent).tint(MorphoTheme.accent)
                Button(editor.focus == nil ? "Show Keyboard" : "Hide Keyboard", systemImage: "keyboard") {
                    editor.focus = editor.focus == nil ? .z : nil
                }
            }
#endif

            if let message = editor.problem ?? (state.requestedFormula == nil ? nil : state.lastError) {
                Text(message).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }

            DisclosureGroup("In DiffLang", isExpanded: $showsProgram) {
                Text((try? editor.program()) ?? "Not finished.")
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.callout)
        }
        .focusable()
        .focused($hasKeyboard)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: press)
        .onChange(of: editor.focus) { if editor.focus != nil { hasKeyboard = true } }
    }

    private func build() { state.build(editor) }

    private func label(_ name: String) -> some View {
        Text(name).font(.system(size: size, design: .serif)).italic()
    }

    private func rangeRow(_ index: Int, _ from: MapField, _ to: MapField) -> some View {
        GridRow {
            label(editor.coordinates.names[index])
            Text("from").font(.callout).foregroundStyle(.secondary)
            box(from)
            Text("to").font(.callout).foregroundStyle(.secondary)
            box(to)
        }
    }

    private func box(_ field: MapField) -> some View {
        let document = editor.documents[field]!
        let isFocused = editor.focus == field
        return ScrollView(.horizontal, showsIndicators: false) {
            MapFormulaView(document: document, isEditing: isFocused, size: size) { editor.place($0, in: field) }
                .padding(.horizontal, 8).padding(.vertical, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 1.9 * size, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 7).fill(.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isFocused ? AnyShapeStyle(MorphoTheme.accent) : AnyShapeStyle(.quaternary)))
        .contentShape(Rectangle())
        .onTapGesture { editor.place(MathInputPosition(offset: document.root.nodes.count), in: field) }
#if os(visionOS)
        .hoverEffect(.highlight)
#endif
        .accessibilityElement(children: .combine)
        .accessibilityLabel(editor.name(field))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { editor.focus = field }
    }

    private func press(_ press: KeyPress) -> KeyPress.Result {
        guard editor.focus != nil else { return .ignored }
        if press.key == .return { build(); return .handled }
        guard press.modifiers.isDisjoint(with: [.command, .control]) else { return .ignored }
        switch press.key {
        case .leftArrow: editor.perform(.move(.left), from: .hardwareKeyboard)
        case .rightArrow: editor.perform(.move(.right), from: .hardwareKeyboard)
        case .upArrow: editor.perform(.move(.up), from: .hardwareKeyboard)
        case .downArrow: editor.perform(.move(.down), from: .hardwareKeyboard)
        case .delete: editor.deleteBackward()
        case .tab: editor.moveFocus(by: press.modifiers.contains(.shift) ? -1 : 1)
        case .escape: editor.focus = nil
        default:
            // Shift-Tab arrives as its own character on the Mac.
            if press.characters == "\u{19}" { editor.moveFocus(by: -1); return .handled }
            guard let character = press.characters.first, press.characters.count == 1 else { return .ignored }
            return editor.type(character) ? .handled : .ignored
        }
        return .handled
    }
}

extension MorphoWorkbenchState {
    /// Builds what the editor holds, or says in the editor what is missing.
    func build(_ editor: MapEditorState) {
        do {
            let input = try editor.input()
            editor.problem = nil
            build(input)
        } catch {
            editor.problem = error.localizedDescription
        }
    }
}
