@preconcurrency import Antlr4
import Foundation
import TektonParsers

indirect enum MathExpression: Sendable {
    case binary(BinaryOperator, MathExpression, MathExpression)
    case call(ResolvedMathFunction, [MathExpression])
    case constant(Constant)
    case number(String)
    case unary(UnaryOperator, MathExpression)
    case variable(String)

    enum BinaryOperator: Sendable {
        case add
        case divide
        case multiply
        case power
        case subtract
    }

    enum Constant: Sendable {
        case pi
    }

    enum UnaryOperator: Sendable {
        case negate
    }
}

extension MathExpression {
    var freeSymbolNames: [String] {
        var names: Set<String> = []
        collectFreeSymbolNames(into: &names)
        return names.sorted()
    }

    private func collectFreeSymbolNames(into names: inout Set<String>) {
        switch self {
        case .variable(let name):
            names.insert(name)
        case .binary(_, let lhs, let rhs):
            lhs.collectFreeSymbolNames(into: &names)
            rhs.collectFreeSymbolNames(into: &names)
        case .unary(_, let value):
            value.collectFreeSymbolNames(into: &names)
        case .call(_, let arguments):
            for argument in arguments {
                argument.collectFreeSymbolNames(into: &names)
            }
        case .constant, .number:
            break
        }
    }
}

struct LaTeXMathExpressionBuilder {
    let root: LaTeXMathParser.ProgContext
    let tokenTextByIndex: [Int: String]
    let functionRegistry: MathFunctionRegistry

    func build() throws -> MathExpression {
        guard let expression = root.expr() else {
            throw LineModelError.parseError("Missing expression root")
        }
        return try buildExpr(expression)
    }

    private func buildExpr(_ context: LaTeXMathParser.ExprContext) throws -> MathExpression {
        guard let additive = context.addExpr() else {
            throw LineModelError.parseError("Missing additive expression")
        }
        return try buildAddExpr(additive)
    }

    private func buildAddExpr(_ context: LaTeXMathParser.AddExprContext) throws -> MathExpression {
        var result: MathExpression?
        var pendingOperator: MathExpression.BinaryOperator?

        for child in context.children ?? [] {
            if let multiplicative = child as? LaTeXMathParser.MulExprContext {
                let value = try buildMulExpr(multiplicative)
                if let current = result {
                    guard let pendingOperator else {
                        throw LineModelError.parseError("Missing additive operator")
                    }
                    result = .binary(pendingOperator, current, value)
                } else {
                    result = value
                }
                pendingOperator = nil
            } else if let terminal = child as? TerminalNode {
                switch terminal.getSymbol()?.getType() {
                case LaTeXMathParser.Tokens.T__0.rawValue:
                    pendingOperator = .add
                case LaTeXMathParser.Tokens.T__1.rawValue:
                    pendingOperator = .subtract
                default:
                    break
                }
            }
        }

        guard let result else {
            throw LineModelError.parseError("Empty additive expression")
        }
        return result
    }

    private func buildMulExpr(_ context: LaTeXMathParser.MulExprContext) throws -> MathExpression {
        var result: MathExpression?
        var pendingOperator: MathExpression.BinaryOperator?

        for child in context.children ?? [] {
            if let unary = child as? LaTeXMathParser.UnaryExprContext {
                let value = try buildUnaryExpr(unary)
                if let current = result {
                    if let pendingOperator {
                        result = .binary(pendingOperator, current, value)
                    } else if hasLeadingUnarySign(unary) {
                        // The grammar can consume + or - as a unary term inside a
                        // mulExpr. Preserve the existing evaluator's interpretation.
                        result = .binary(.add, current, value)
                    } else {
                        result = .binary(.multiply, current, value)
                    }
                } else {
                    result = value
                }
                pendingOperator = nil
            } else if let terminal = child as? TerminalNode,
                      terminal.getSymbol()?.getType() == LaTeXMathParser.Tokens.MULOP.rawValue {
                guard let symbol = tokenText(of: terminal) else {
                    throw LineModelError.parseError("Missing multiplicative operator text")
                }
                switch symbol {
                case "*", "\\cdot", "\\times":
                    pendingOperator = .multiply
                case "/":
                    pendingOperator = .divide
                default:
                    throw LineModelError.unsupported("mul operator \(symbol)")
                }
            }
        }

        guard let result else {
            throw LineModelError.parseError("Empty multiplicative expression")
        }
        return result
    }

    private func buildUnaryExpr(_ context: LaTeXMathParser.UnaryExprContext) throws -> MathExpression {
        if let power = context.powExpr() {
            return try buildPowExpr(power)
        }
        guard let nested = context.unaryExpr() else {
            throw LineModelError.parseError("Invalid unary expression")
        }

        let value = try buildUnaryExpr(nested)
        guard let terminal = context.children?.compactMap({ $0 as? TerminalNode }).first,
              terminal.getSymbol()?.getType() == LaTeXMathParser.Tokens.T__1.rawValue else {
            return value
        }
        return .unary(.negate, value)
    }

    private func buildPowExpr(_ context: LaTeXMathParser.PowExprContext) throws -> MathExpression {
        guard let postfix = context.postfix() else {
            throw LineModelError.parseError("Missing power base")
        }
        let base = try buildPostfix(postfix)
        guard let exponent = context.powExpr() else {
            return base
        }
        return .binary(.power, base, try buildPowExpr(exponent))
    }

    private func buildPostfix(_ context: LaTeXMathParser.PostfixContext) throws -> MathExpression {
        guard let primary = context.primary() else {
            throw LineModelError.parseError("Missing primary expression")
        }
        var value = try buildPrimary(primary)

        if let scripts = context.scripts() {
            var isExponent = false
            for child in scripts.children ?? [] {
                if let terminal = child as? TerminalNode {
                    isExponent = terminal.getSymbol()?.getType()
                        == LaTeXMathParser.Tokens.T__2.rawValue
                } else if let group = child as? LaTeXMathParser.GroupContext {
                    if isExponent {
                        value = .binary(.power, value, try buildGroup(group))
                    }
                    isExponent = false
                }
            }
        }

        return value
    }

    private func buildPrimary(_ context: LaTeXMathParser.PrimaryContext) throws -> MathExpression {
        if let numberNode = context.NUMBER(), let number = tokenText(of: numberNode) {
            guard Double(number) != nil else {
                throw LineModelError.parseError("Invalid number: \(number)")
            }
            return .number(number)
        }

        if let identifierNode = context.ID(), let identifier = tokenText(of: identifierNode) {
            return .variable(identifier)
        }

        if let greekNode = context.greek()?.CMD_GREEK(),
           let greek = tokenText(of: greekNode),
           greek == "\\pi" {
            return .constant(.pi)
        }

        if let functionToken = context.CMD_FUNC(),
           let functionName = tokenText(of: functionToken),
           let argument = context.arg() {
            let resolved: ResolvedMathFunction
            do {
                resolved = try functionRegistry.resolve(latexName: functionName, arity: 1)
            } catch {
                throw LineModelError.unsupported(error.localizedDescription)
            }
            return .call(resolved, [try buildArg(argument)])
        }

        if let fraction = context.frac() {
            let expressions = fraction.expr()
            guard expressions.count == 2 else {
                throw LineModelError.parseError("Invalid fraction")
            }
            return .binary(
                .divide,
                try buildExpr(expressions[0]),
                try buildExpr(expressions[1])
            )
        }

        if let expression = context.expr() {
            return try buildExpr(expression)
        }

        if context.nabla() != nil || context.partial() != nil {
            throw LineModelError.unsupported("nabla/partial in line expression")
        }

        throw LineModelError.unsupported("primary expression form")
    }

    private func buildGroup(_ context: LaTeXMathParser.GroupContext) throws -> MathExpression {
        guard let expression = context.expr() else {
            throw LineModelError.parseError("Empty group")
        }
        return try buildExpr(expression)
    }

    private func buildArg(_ context: LaTeXMathParser.ArgContext) throws -> MathExpression {
        guard let expression = context.expr() else {
            throw LineModelError.parseError("Missing function argument")
        }
        return try buildExpr(expression)
    }

    private func tokenText(of node: TerminalNode) -> String? {
        guard let symbol = node.getSymbol() else { return nil }
        let index = symbol.getTokenIndex()
        if index >= 0, let text = tokenTextByIndex[index] {
            return text
        }
        return symbol.getText()
    }

    private func hasLeadingUnarySign(_ context: LaTeXMathParser.UnaryExprContext) -> Bool {
        guard context.powExpr() == nil, context.unaryExpr() != nil else { return false }
        guard let terminal = context.children?.compactMap({ $0 as? TerminalNode }).first else {
            return false
        }
        let type = terminal.getSymbol()?.getType()
        return type == LaTeXMathParser.Tokens.T__0.rawValue
            || type == LaTeXMathParser.Tokens.T__1.rawValue
    }
}
