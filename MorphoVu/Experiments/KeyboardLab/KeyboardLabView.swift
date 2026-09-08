import MathInputCore
import SwiftUI

private enum MathNotationMode: String, CaseIterable, Identifiable {
  case unicode
  case ascii
  case latex

  var id: String { rawValue }

  var title: String {
    switch self {
    case .unicode: "Unicode"
    case .ascii: "ASCII"
    case .latex: "LaTeX"
    }
  }
}

struct KeyboardLabView: View {
  @Environment(\.colorScheme) private var colorScheme
  @State private var document = MathInputDocument()
  @State private var query = ""
  @State private var identifier = ""
  @State private var notationMode = MathNotationMode.unicode
  @State private var inputSource = MathInputSource.virtualKeyboard
  @State private var errorMessage: String?

  private let reducer = MathInputReducer()
  private let symbols = MathSymbolCatalog.geometricStarter
  private let templates = MathTemplateCatalog.mathematicalDefaults

  private var palette: LabTheme.Palette {
    LabTheme.palette(for: colorScheme)
  }

  private var filteredSymbols: [MathSymbolDefinition] {
    symbols.search(query.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        header
        editorCard
        controls

        ViewThatFits(in: .horizontal) {
          HStack(alignment: .top, spacing: 20) {
            symbolPalette
            templatePalette
          }

          VStack(alignment: .leading, spacing: 20) {
            symbolPalette
            templatePalette
          }
        }
      }
      .padding(24)
    }
    .foregroundStyle(palette.ink)
    .tint(palette.accent)
    .background(
      LinearGradient(
        colors: [palette.shellStart, palette.shellEnd],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
    )
  }

  private var header: some View {
    HStack(alignment: .center, spacing: 18) {
      Image(systemName: "function")
        .font(.system(size: 36, weight: .semibold))
        .foregroundStyle(palette.accentStrong)
        .frame(width: 72, height: 72)
        .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 18))

      VStack(alignment: .leading, spacing: 8) {
        Text("Semantic Math Input Lab")
          .font(.largeTitle.bold())

        Text(
          "One structured document, whether input arrives from touch, hardware keys, accessibility, or a spatial tool."
        )
        .foregroundStyle(palette.secondaryInk)

        Text(
          "Keys dispatch semantic commands. Unicode, ASCII, and LaTeX are views of the same symbol identity."
        )
        .font(.subheadline)
        .foregroundStyle(palette.secondaryInk)
      }
    }
    .labCard(palette: palette, cornerRadius: 28)
  }

  private var editorCard: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label("Structured Document", systemImage: "text.cursor")
          .font(.title3.bold())
        Spacer()
        Text("revision \(document.revision)")
          .font(.caption.monospaced())
          .foregroundStyle(palette.secondaryInk)
      }

      Text(renderedDocument)
        .font(.system(.title2, design: .monospaced))
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .padding(18)
        .foregroundStyle(palette.outputInk)
        .background(palette.outputPanel, in: RoundedRectangle(cornerRadius: 18))

      HStack(spacing: 14) {
        Label(
          "\(document.root.nodes.count) root nodes",
          systemImage: "point.3.connected.trianglepath.dotted")
        Label("depth \(document.cursor.slotPath.steps.count)", systemImage: "arrow.down.right")
        if document.selection != nil {
          Label("selection", systemImage: "selection.pin.in.out")
        }
        Spacer()
        Text(errorMessage ?? "Ready")
          .foregroundStyle(errorMessage == nil ? palette.secondaryInk : Color.red)
      }
      .font(.caption)
    }
    .labCard(palette: palette, cornerRadius: 28)
  }

  private var controls: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Editing")
        .font(.title3.bold())

      ViewThatFits(in: .horizontal) {
        HStack(alignment: .bottom, spacing: 18) {
          notationPicker
          sourcePicker
          identifierInput
        }

        VStack(alignment: .leading, spacing: 14) {
          notationPicker
          sourcePicker
          identifierInput
        }
      }

      HStack(spacing: 8) {
        commandButton("Left", systemImage: "arrow.left", command: .move(.left))
        commandButton("Right", systemImage: "arrow.right", command: .move(.right))
        commandButton("Up", systemImage: "arrow.up", command: .move(.up))
        commandButton("Down", systemImage: "arrow.down", command: .move(.down))
        Divider().frame(height: 24)
        commandButton(
          "Select Left", systemImage: "arrow.left.to.line", command: .extendSelection(.left))
        commandButton(
          "Select Right", systemImage: "arrow.right.to.line", command: .extendSelection(.right))
        commandButton("Delete", systemImage: "delete.left", command: .delete(.backward))
        Button("Clear") {
          document = MathInputDocument()
          errorMessage = nil
        }
        .buttonStyle(.bordered)
      }
      .labelStyle(.iconOnly)
      .help("Move, select, delete, or reset the structured document")
    }
    .labTintedCard(palette: palette)
  }

  private var notationPicker: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Notation").font(.headline)
      Picker("Notation", selection: $notationMode) {
        ForEach(MathNotationMode.allCases) { mode in
          Text(mode.title).tag(mode)
        }
      }
      .pickerStyle(.segmented)
      .frame(maxWidth: 320)
    }
  }

  private var sourcePicker: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Input provenance").font(.headline)
      Picker("Input provenance", selection: $inputSource) {
        Text("Virtual").tag(MathInputSource.virtualKeyboard)
        Text("Hardware").tag(MathInputSource.hardwareKeyboard)
        Text("Touch").tag(MathInputSource.touch)
        Text("Spatial").tag(MathInputSource.spatial)
        Text("Accessibility").tag(MathInputSource.accessibility)
      }
      .pickerStyle(.menu)
    }
  }

  private var identifierInput: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Identifier or literal").font(.headline)
      HStack {
        TextField("α, X, p, 2…", text: $identifier)
          .pythonTextInputTraits()
          .textFieldStyle(.roundedBorder)
          .onSubmit(insertIdentifier)
        Button("Insert", action: insertIdentifier)
          .buttonStyle(.borderedProminent)
          .disabled(identifier.isEmpty)
      }
      .frame(maxWidth: 360)
    }
  }

  private var symbolPalette: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label("Semantic Symbols", systemImage: "character.cursor.ibeam")
        .font(.title3.bold())

      TextField("Search symbol, alias, or category", text: $query)
        .pythonTextInputTraits()
        .textFieldStyle(.roundedBorder)

      LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
        ForEach(filteredSymbols) { definition in
          Button {
            apply(.insertSymbol(definition.id))
          } label: {
            HStack(spacing: 10) {
              Text(notation(for: definition))
                .font(.title2.weight(.semibold))
                .frame(minWidth: 34)
              VStack(alignment: .leading, spacing: 2) {
                Text(definition.name)
                  .font(.subheadline.weight(.semibold))
                Text(definition.id.rawValue)
                  .font(.caption2.monospaced())
                  .foregroundStyle(palette.secondaryInk)
                  .lineLimit(1)
              }
              Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .buttonStyle(.plain)
          .background(palette.keyFill, in: RoundedRectangle(cornerRadius: 16))
          .overlay(
            RoundedRectangle(cornerRadius: 16)
              .stroke(palette.keyBorder, lineWidth: 1)
          )
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .labCard(palette: palette, cornerRadius: 24)
  }

  private var templatePalette: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label("Structures", systemImage: "square.stack.3d.up")
        .font(.title3.bold())

      Text(
        "With a selection, fractions, powers, indices, and parentheses wrap it as one undoable edit."
      )
      .font(.footnote)
      .foregroundStyle(palette.secondaryInk)

      ForEach(templates.definitions) { definition in
        Button {
          applyTemplate(definition)
        } label: {
          HStack {
            Image(systemName: templateIcon(definition.id))
              .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
              Text(definition.name)
                .font(.headline)
              Text(definition.slotRoles.map(\.rawValue).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            }
            Spacer()
            if document.selection != nil, definition.wrappingSlotIndex != nil {
              Text("Wrap")
                .font(.caption.bold())
                .foregroundStyle(palette.accentStrong)
            }
          }
          .padding(12)
        }
        .buttonStyle(.plain)
        .background(palette.panelElevated, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
          RoundedRectangle(cornerRadius: 16)
            .stroke(palette.panelStroke, lineWidth: 1)
        )
      }

      Spacer(minLength: 0)
    }
    .frame(minWidth: 300, maxWidth: 380, maxHeight: .infinity, alignment: .topLeading)
    .labTintedCard(palette: palette)
  }

  private func commandButton(
    _ title: String,
    systemImage: String,
    command: MathInputCommand
  ) -> some View {
    Button {
      apply(command)
    } label: {
      Label(title, systemImage: systemImage)
    }
    .buttonStyle(.bordered)
    .help(title)
  }

  private func insertIdentifier() {
    let value = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return }
    let isLiteral = value.allSatisfy { $0.isNumber || $0 == "." }
    apply(isLiteral ? .insertLiteral(value) : .insertIdentifier(value))
    identifier = ""
  }

  private func applyTemplate(_ definition: MathTemplateDefinition) {
    if document.selection != nil, definition.wrappingSlotIndex != nil {
      apply(.wrapSelection(definition.id))
    } else {
      apply(.insertTemplate(definition.id))
    }
  }

  private func apply(_ command: MathInputCommand) {
    do {
      document = try reducer.applying(
        MathInputEvent(command: command, source: inputSource),
        to: document
      )
      errorMessage = nil
    } catch {
      errorMessage = String(describing: error)
    }
  }

  private var renderedDocument: String {
    render(document.root, at: .root)
  }

  private func render(_ slot: MathInputSlot, at path: MathInputSlotPath) -> String {
    let selectionBounds: (lower: Int, upper: Int)? = {
      guard let selection = document.selection,
        selection.anchor.slotPath == path,
        selection.focus.slotPath == path
      else { return nil }
      return (
        min(selection.anchor.offset, selection.focus.offset),
        max(selection.anchor.offset, selection.focus.offset)
      )
    }()

    var parts: [String] = []
    for boundary in 0...slot.nodes.count {
      if selectionBounds?.lower == boundary { parts.append("⟦") }
      if document.cursor.slotPath == path, document.cursor.offset == boundary {
        parts.append("▏")
      }
      if selectionBounds?.upper == boundary { parts.append("⟧") }
      if boundary < slot.nodes.count {
        parts.append(render(slot.nodes[boundary], parentPath: path))
      }
    }
    let result = parts.joined(separator: " ")
    return result.isEmpty ? "□" : result
  }

  private func render(_ node: MathInputNode, parentPath: MathInputSlotPath) -> String {
    switch node.content {
    case .symbol(let id):
      guard let definition = symbols[id] else { return id.rawValue }
      return notation(for: definition)

    case .identifier(let value), .literal(let value):
      return value

    case .template(let template):
      let renderedSlots = template.slots.enumerated().map { index, slot in
        render(
          slot,
          at: MathInputSlotPath(
            steps: parentPath.steps + [
              MathInputPathStep(templateNodeID: node.id, slotIndex: index)
            ]
          )
        )
      }
      return render(template.id, slots: renderedSlots)
    }
  }

  private func render(_ id: MathTemplateID, slots: [String]) -> String {
    func slot(_ index: Int) -> String {
      slots.indices.contains(index) ? slots[index] : "□"
    }

    switch (id.rawValue, notationMode) {
    case ("arithmetic.fraction", .latex):
      return "\\frac{\(slot(0))}{\(slot(1))}"
    case ("arithmetic.fraction", _):
      return "(\(slot(0))) / (\(slot(1)))"
    case ("arithmetic.power", .latex):
      return "{\(slot(0))}^{\(slot(1))}"
    case ("arithmetic.power", _):
      return "\(slot(0)) ^ \(slot(1))"
    case ("tensor.subscript", .latex):
      return "{\(slot(0))}_{\(slot(1))}"
    case ("tensor.subscript", _):
      return "\(slot(0))_\(slot(1))"
    case ("tensor.superscript", .latex):
      return "{\(slot(0))}^{\(slot(1))}"
    case ("tensor.superscript", _):
      return "\(slot(0))^\(slot(1))"
    case ("geometry.pairing", .latex):
      return "\\langle \(slot(0)), \(slot(1)) \\rangle"
    case ("geometry.pairing", _):
      return "⟨\(slot(0)), \(slot(1))⟩"
    case ("group.parentheses", .latex):
      return "\\left(\(slot(0))\\right)"
    case ("group.parentheses", _):
      return "(\(slot(0)))"
    default:
      return "\(id.rawValue)(\(slots.joined(separator: ", ")))"
    }
  }

  private func notation(for definition: MathSymbolDefinition) -> String {
    switch notationMode {
    case .unicode:
      definition.notation.unicode
        ?? definition.notation.ascii
        ?? definition.id.rawValue
    case .ascii:
      definition.notation.ascii
        ?? definition.notation.unicode
        ?? definition.id.rawValue
    case .latex:
      definition.notation.latex
        ?? definition.notation.unicode
        ?? definition.notation.ascii
        ?? definition.id.rawValue
    }
  }

  private func templateIcon(_ id: MathTemplateID) -> String {
    switch id.rawValue {
    case "arithmetic.fraction": "divide"
    case "arithmetic.power": "textformat.superscript"
    case "tensor.subscript": "textformat.subscript"
    case "tensor.superscript": "textformat.superscript"
    case "geometry.pairing": "chevron.left.forwardslash.chevron.right"
    case "group.parentheses": "parentheses"
    default: "square.dashed"
    }
  }
}

extension View {
  fileprivate func labCard(palette: LabTheme.Palette, cornerRadius: CGFloat) -> some View {
    padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(palette.panel)
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .stroke(palette.panelStroke, lineWidth: 1)
      )
      .shadow(color: palette.softShadow, radius: 14, y: 8)
  }

  fileprivate func labTintedCard(palette: LabTheme.Palette) -> some View {
    padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        RoundedRectangle(cornerRadius: 24, style: .continuous)
          .fill(palette.panelTint)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 24, style: .continuous)
          .stroke(palette.panelTintStroke, lineWidth: 1)
      )
      .shadow(color: palette.softShadow, radius: 12, y: 6)
  }
}

#Preview {
  KeyboardLabView()
}
