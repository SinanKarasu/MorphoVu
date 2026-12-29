import DiffLangSwiftCore
import Foundation
import MathInputCore

/// The symbols and structures of the map keyboard, and how a structured formula and
/// DiffLang text turn into each other. DiffLang decides what a formula means: the
/// keyboard only writes it.
enum MapNotation {
    static let functions = ["sin", "cos", "tan", "exp", "log", "sinh", "cosh", "tanh", "asin", "acos", "atan", "sqrt", "abs"]

    static let symbols: [MathSymbolID: (shown: String, text: String)] = [
        "arithmetic.add": ("+", "+"), "arithmetic.subtract": ("−", "-"), "arithmetic.multiply": ("·", "*"),
        "constant.pi": ("π", "π"),
    ]

    static func function(_ name: String) -> MathTemplateID { MathTemplateID(rawValue: "function." + name) }

    static func functionName(_ id: MathTemplateID) -> String? {
        id.rawValue.hasPrefix("function.") ? String(id.rawValue.dropFirst("function.".count)) : nil
    }

    static let reducer: MathInputReducer = {
        let definitions = functions.map {
            MathTemplateDefinition(id: function($0), name: $0, slotRoles: ["argument"], wrappingSlotIndex: 0)
        }
        // The names above are distinct, so this cannot fail.
        return MathInputReducer(templates: try! MathTemplateCatalog(
            MathTemplateCatalog.mathematicalDefaults.definitions + definitions))
    }()

    // MARK: To DiffLang

    /// The formula as DiffLang text, with only the parentheses it needs.
    static func text(_ document: MathInputDocument) throws -> String {
        let node: SemanticNode
        do { node = try parse(raw(document.root)) } catch let error as MapInputError { throw error } catch {
            throw MapInputError.unfinished
        }
        guard let text = node.formulaText else { throw MapInputError.unfinished }
        return text
    }

    private static func parse(_ text: String) throws -> SemanticNode {
        let statements = try GeometryProgramParser().parse(text).statements
        guard statements.count == 1, case .expression(let node) = statements[0].form else { throw MapInputError.unfinished }
        return node
    }

    private static func raw(_ slot: MathInputSlot) throws -> String {
        guard !slot.nodes.isEmpty else { throw MapInputError.empty }
        var result = "", followsValue = false, followsDigit = false
        for node in slot.nodes {
            var isValue = true, isDigit = false
            let piece: String
            switch node.content {
            case .literal(let digits): (piece, isDigit) = (digits, true)
            case .identifier(let name): piece = name
            case .symbol(let id):
                guard let symbol = symbols[id] else { throw MapInputError.unfinished }
                (piece, isValue) = (symbol.text, id == "constant.pi")
            case .template(let template):
                let slots = try template.slots.map(raw)
                piece = switch template.id {
                case "arithmetic.fraction": "((\(slots[0]))/(\(slots[1])))"
                case "arithmetic.power": "((\(slots[0]))^(\(slots[1])))"
                case "group.parentheses": "(\(slots[0]))"
                default:
                    if let name = functionName(template.id) { "\(name)(\(slots[0]))" } else { throw MapInputError.unfinished }
                }
            }
            // As on paper, two values side by side are multiplied. Digits make a number.
            if followsValue, isValue, !(followsDigit && isDigit) { result += "*" }
            result += piece
            (followsValue, followsDigit) = (isValue, isDigit)
        }
        return result
    }

    // MARK: From DiffLang

    static func document(_ text: String) throws -> MathInputDocument {
        var writer = Writer()
        let nodes = try writer.write(try parse(text)).nodes
        return MathInputDocument(root: MathInputSlot(role: "root", nodes: nodes),
                                 cursor: MathInputPosition(offset: nodes.count), nextNodeID: writer.next)
    }

    private struct Writer {
        /// Higher binds tighter.
        enum Binding: Int { case sum, product, negation, power, atom }
        typealias Written = (nodes: [MathInputNode], binding: Binding)
        var next: UInt64 = 1

        mutating func node(_ content: MathInputNodeContent) -> MathInputNode {
            defer { next += 1 }
            return MathInputNode(id: MathInputNodeID(rawValue: next), content: content)
        }

        mutating func template(_ id: MathTemplateID, _ slots: [[MathInputNode]]) -> MathInputNode {
            let roles = reducer.templates[id]!.slotRoles
            return node(.template(MathInputTemplate(id: id, slots: zip(roles, slots).map { MathInputSlot(role: $0, nodes: $1) })))
        }

        mutating func operand(_ value: SemanticNode, _ least: Binding) throws -> [MathInputNode] {
            let written = try write(value)
            return written.binding.rawValue < least.rawValue ? [template("group.parentheses", [written.nodes])] : written.nodes
        }

        mutating func write(_ value: SemanticNode) throws -> Written {
            switch value {
            case .attributed, .literal(.integer), .literal(.real):
                guard let digits = value.formulaText, digits.allSatisfy({ $0.isNumber || $0 == "." }) else { throw MapInputError.unfinished }
                return (digits.map { node(.literal(String($0))) }, .atom)
            case .variable(let variable):
                let isPi = GeometryBuiltins.constant(named: variable.name) != nil
                return ([node(isPi ? .symbol("constant.pi") : .identifier(variable.name))], .atom)
            case .application(let symbol, let arguments):
                switch (symbol, arguments.count) {
                case (SemanticSymbols.arithmeticAdd, 2), (SemanticSymbols.arithmeticSubtract, 2):
                    let sign: MathSymbolID = symbol == SemanticSymbols.arithmeticAdd ? "arithmetic.add" : "arithmetic.subtract"
                    return (try operand(arguments[0], .sum) + [node(.symbol(sign))] + operand(arguments[1], .product), .sum)
                case (SemanticSymbols.arithmeticNegate, 1):
                    return ([node(.symbol("arithmetic.subtract"))] + (try operand(arguments[0], .power)), .negation)
                case (SemanticSymbols.arithmeticMultiply, 2):
                    let left = try operand(arguments[0], .product), right = try operand(arguments[1], .power)
                    // Without a dot, digits would run together and a power would look like one of both.
                    let needsDot = if case .literal = right.first?.content { true } else { false }
                    return (left + (needsDot ? [node(.symbol("arithmetic.multiply"))] : []) + right, .product)
                case (SemanticSymbols.arithmeticDivide, 2):
                    return ([template("arithmetic.fraction", [try write(arguments[0]).nodes, try write(arguments[1]).nodes])], .power)
                case (SemanticSymbols.arithmeticPower, 2):
                    return ([template("arithmetic.power", [try operand(arguments[0], .atom), try write(arguments[1]).nodes])], .power)
                default:
                    guard arguments.count == 1, let name = GeometryBuiltins.name(of: symbol), functions.contains(name) else {
                        throw MapInputError.unfinished
                    }
                    return ([template(function(name), [try write(arguments[0]).nodes])], .atom)
                }
            default: throw MapInputError.unfinished
            }
        }
    }
}

enum MapInputError: LocalizedError {
    case empty, unfinished
    case field(String, any Error)

    var errorDescription: String? {
        switch self {
        case .empty: "Something is missing in an empty box."
        case .unfinished: "The formula is not finished."
        case .field(let name, let error): "\(name): \(error.localizedDescription)"
        }
    }
}
