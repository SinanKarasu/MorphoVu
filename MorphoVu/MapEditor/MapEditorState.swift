import Foundation
import MathInputCore
import Observation

/// One formula of the map editor.
enum MapField: Hashable, CaseIterable {
    case firstFrom, firstTo, secondFrom, secondTo, x, y, z, thickness
}

/// Names of the two coordinates on the surface.
enum MapCoordinates: String, CaseIterable, Identifiable {
    case uv, xy, rφ, θφ

    var id: Self { self }
    var names: [String] { rawValue.map(String.init) }
}

/// A map F from a surface S into space, as it is being entered. The surface has one
/// chart, whose ranges are the domain. What counts is `program`: DiffLang text.
@MainActor
@Observable
final class MapEditorState {
    private(set) var documents: [MapField: MathInputDocument] = [:]
    var focus: MapField?
    var problem: String?

    var coordinates: MapCoordinates = .uv {
        didSet {
            let renamed = Dictionary(uniqueKeysWithValues: zip(oldValue.names, coordinates.names))
            for field in documents.keys { documents[field]!.root.rename(renamed) }
        }
    }

    init(_ example: MapExample = .saddle) { show(example) }

    func show(_ example: MapExample) {
        coordinates = example.coordinates
        for (field, text) in zip(MapField.allCases, example.texts) {
            // The examples are part of the app, and a test reads all of them.
            documents[field] = try! MapNotation.document(text)
        }
        problem = nil
    }

    // MARK: The result

    func name(_ field: MapField) -> String {
        switch field {
        case .firstFrom, .firstTo: "Range of \(coordinates.names[0])"
        case .secondFrom, .secondTo: "Range of \(coordinates.names[1])"
        case .x: "x"
        case .y: "y"
        case .z: "z"
        case .thickness: "Thickness"
        }
    }

    private func text(_ field: MapField) throws -> String {
        do { return try MapNotation.text(documents[field]!) } catch { throw MapInputError.field(name(field), error) }
    }

    func program() throws -> String {
        let (first, second) = (coordinates.names[0], coordinates.names[1])
        return """
        let E3 = Euclidean(3)
        let space = cartesian(E3)
        manifold S dimension 2
        chart \(coordinates.rawValue) on S coordinates (\(first) in (\(try text(.firstFrom)), \(try text(.firstTo))), \
        \(second) in (\(try text(.secondFrom)), \(try text(.secondTo))))
        map F on \(coordinates.rawValue) → E3 = coordinates(space, [
          \(try text(.x)),
          \(try text(.y)),
          \(try text(.z))])
        """
    }

    func input() throws -> FormulaSolidInput {
        try FormulaSolidInput(program: program(), map: "F", thickness: text(.thickness))
    }

    // MARK: Editing

    func perform(_ command: MathInputCommand, from source: MathInputSource = .virtualKeyboard) {
        edit { try MapNotation.reducer.applying(MathInputEvent(command: command, source: source), to: $0) }
    }

    private func edit(_ change: (MathInputDocument) throws -> MathInputDocument) {
        guard let focus, let document = documents[focus], let changed = try? change(document) else { return }
        documents[focus] = changed
        problem = nil
    }

    func place(_ position: MathInputPosition, in field: MapField) {
        focus = field
        perform(.setCursor(position))
    }

    func moveFocus(by step: Int) {
        let all = MapField.allCases
        guard let focus, let index = all.firstIndex(of: focus) else { return }
        self.focus = all[(index + step + all.count) % all.count]
    }

    func clear() {
        guard let focus else { return }
        documents[focus] = MathInputDocument()
    }

    /// Puts what stands before the cursor into a new structure: `x` becomes the base of a
    /// power or the top of a fraction. With nothing there, the structure starts empty.
    func wrap(in template: MathTemplateID) {
        edit { document in
            var document = document
            let nodes = document.slotAtCursor.nodes, end = document.cursor.offset
            var start = end
            while start > 0, case .literal = nodes[start - 1].content { start -= 1 }
            if start == end, end > 0 {
                if case .symbol(let id) = nodes[end - 1].content, id != "constant.pi" {} else { start -= 1 }
            }
            guard start < end else { return try MapNotation.reducer.applying(.insertTemplate(template), to: document) }
            document.selection = MathInputSelection(
                anchor: MathInputPosition(slotPath: document.cursor.slotPath, offset: start), focus: document.cursor)
            return try MapNotation.reducer.applying(.wrapSelection(template), to: document)
        }
    }

    func square() {
        wrap(in: "arithmetic.power")
        edit { document in
            var document = document
            let reducer = MapNotation.reducer
            let isEmptyBase = document.cursor.slotPath.steps.last?.slotIndex == 0
            if isEmptyBase { document = try reducer.applying(.move(.down), to: document) }
            document = try reducer.applying(.insertLiteral("2"), to: document)
            return try reducer.applying(.move(isEmptyBase ? .up : .right), to: document)
        }
    }

    func deleteBackward() {
        edit { document in
            let reducer = MapNotation.reducer
            // At the front of a box, deleting takes the structure away and keeps its content.
            if document.cursor.offset == 0, let step = document.cursor.slotPath.steps.last {
                let container = MathInputSlotPath(steps: document.cursor.slotPath.steps.dropLast())
                guard let nodes = document.slot(at: container)?.nodes,
                      let index = nodes.firstIndex(where: { $0.id == step.templateNodeID }),
                      case .template(let template) = nodes[index].content else { return document }
                // Two contents would run together, so go to the end of the first instead.
                if template.slots.filter({ !$0.nodes.isEmpty }).count > 1 {
                    return try reducer.applying(.move(step.slotIndex > 0 ? .up : .left), to: document).atEndOfSlot(step.slotIndex > 0)
                }
                var document = document
                document.root.update(container.steps[...]) {
                    $0.nodes.replaceSubrange(index...index, with: template.slots.flatMap(\.nodes))
                }
                let before = template.slots.prefix(step.slotIndex).reduce(0) { $0 + $1.nodes.count }
                document.cursor = MathInputPosition(slotPath: container, offset: index + before)
                return document
            }
            // Into a structure rather than deleting all of it at once.
            if document.cursor.offset > 0, case .template = document.slotAtCursor.nodes[document.cursor.offset - 1].content {
                return try reducer.applying(.move(.left), to: document)
            }
            return try reducer.applying(.delete(.backward), to: document)
        }
    }

    // MARK: A real keyboard

    /// Returns false for a character that means nothing here.
    func type(_ character: Character) -> Bool {
        switch character {
        case "0"..."9", ".": perform(.insertLiteral(String(character)), from: .hardwareKeyboard)
        case "+": perform(.insertSymbol("arithmetic.add"), from: .hardwareKeyboard)
        case "-", "−": perform(.insertSymbol("arithmetic.subtract"), from: .hardwareKeyboard)
        case "*", "·": perform(.insertSymbol("arithmetic.multiply"), from: .hardwareKeyboard)
        case "π": perform(.insertSymbol("constant.pi"), from: .hardwareKeyboard)
        case "/": wrap(in: "arithmetic.fraction")
        case "^": wrap(in: "arithmetic.power")
        case "(": perform(.insertTemplate("group.parentheses"), from: .hardwareKeyboard)
        case ")": leave()
        case _ where character.isLetter: typeLetter(character)
        default: return false
        }
        return true
    }

    /// Moves out of the parentheses or function the cursor is in.
    private func leave() {
        edit { document in
            var document = document
            while let step = document.cursor.slotPath.steps.last {
                let container = MathInputSlotPath(steps: document.cursor.slotPath.steps.dropLast())
                guard let nodes = document.slot(at: container)?.nodes,
                      let index = nodes.firstIndex(where: { $0.id == step.templateNodeID }),
                      case .template(let template) = nodes[index].content else { break }
                document.cursor = MathInputPosition(slotPath: container, offset: index + 1)
                if template.id == "group.parentheses" || MapNotation.functionName(template.id) != nil { break }
            }
            return document
        }
    }

    /// The letters of a function's name become the function as soon as they are complete.
    private func typeLetter(_ letter: Character) {
        // "sin" is complete before "sinh" is.
        if letter == "h", let focus, let document = documents[focus], document.slotAtCursor.nodes.isEmpty,
           let step = document.cursor.slotPath.steps.last,
           case .template(let template)? = document.slot(at: MathInputSlotPath(steps: document.cursor.slotPath.steps.dropLast()))?
               .nodes.first(where: { $0.id == step.templateNodeID })?.content,
           let name = MapNotation.functionName(template.id), MapNotation.functions.contains(name + "h") {
            deleteBackward()
            return perform(.insertTemplate(MapNotation.function(name + "h")), from: .hardwareKeyboard)
        }
        perform(.insertIdentifier(String(letter)), from: .hardwareKeyboard)
        edit { document in
            let letters = document.slotAtCursor.nodes.prefix(document.cursor.offset).reversed().prefix {
                if case .identifier(let name) = $0.content { name.count == 1 } else { false }
            }.reversed().map { node -> String in
                if case .identifier(let name) = node.content { name } else { "" }
            }
            for start in letters.indices {
                let word = letters[start...].joined()
                guard word == "pi" || MapNotation.functions.contains(word) else { continue }
                var document = document
                for _ in start..<letters.count { document = try MapNotation.reducer.applying(.delete(.backward), to: document) }
                return try MapNotation.reducer.applying(
                    word == "pi" ? .insertSymbol("constant.pi") : .insertTemplate(MapNotation.function(word)), to: document)
            }
            return document
        }
    }
}

extension MathInputDocument {
    func slot(at path: MathInputSlotPath) -> MathInputSlot? {
        path.steps.reduce(root) { slot, step in
            guard case .template(let template)? = slot?.nodes.first(where: { $0.id == step.templateNodeID })?.content,
                  template.slots.indices.contains(step.slotIndex) else { return nil }
            return template.slots[step.slotIndex]
        }
    }

    var slotAtCursor: MathInputSlot { slot(at: cursor.slotPath) ?? root }

    fileprivate func atEndOfSlot(_ applies: Bool) -> MathInputDocument {
        var document = self
        if applies { document.cursor.offset = slotAtCursor.nodes.count }
        return document
    }
}

private extension MathInputSlot {
    mutating func update(_ steps: ArraySlice<MathInputPathStep>, _ change: (inout MathInputSlot) -> Void) {
        guard let step = steps.first else { return change(&self) }
        guard let index = nodes.firstIndex(where: { $0.id == step.templateNodeID }),
              case .template(var template) = nodes[index].content else { return }
        template.slots[step.slotIndex].update(steps.dropFirst(), change)
        nodes[index].content = .template(template)
    }

    mutating func rename(_ names: [String: String]) {
        for index in nodes.indices {
            switch nodes[index].content {
            case .identifier(let name): nodes[index].content = .identifier(names[name] ?? name)
            case .template(var template):
                for slot in template.slots.indices { template.slots[slot].rename(names) }
                nodes[index].content = .template(template)
            case .symbol, .literal: break
            }
        }
    }
}

enum MapExample: String, CaseIterable, Identifiable {
    case saddle, ripple, torus, helicoid, catenoid

    var id: Self { self }
    var title: String { rawValue.capitalized }
    var coordinates: MapCoordinates { self == .saddle || self == .ripple ? .xy : .uv }

    /// In the order of `MapField`: both ranges, x, y, z, thickness.
    var texts: [String] {
        switch self {
        case .saddle: ["-0.8", "0.8", "-0.8", "0.8", "x", "y", "x^2 - y^2", "0.08"]
        case .ripple: ["-1", "1", "-1", "1", "x", "y", "0.1*cos(6*(x^2 + y^2))", "0.04"]
        case .torus: ["0", "2*π", "0", "2*π",
                      "(0.8 + 0.3*cos(v))*cos(u)", "(0.8 + 0.3*cos(v))*sin(u)", "0.3*sin(v)", "0.06"]
        case .helicoid: ["-0.8", "0.8", "-π", "π", "u*cos(v)", "u*sin(v)", "v/4", "0.06"]
        case .catenoid: ["0", "2*π", "-1.2", "1.2", "cosh(v)*cos(u)/2", "cosh(v)*sin(u)/2", "v/2", "0.05"]
        }
    }
}
