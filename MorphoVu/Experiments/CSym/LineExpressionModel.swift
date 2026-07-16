@preconcurrency import Antlr4
import Foundation
import TektonParsers

struct PlotPointN {
    var x: Double
    var y: Double
    var z: Double
    var t: Double
    var w: Double
}

struct LinePlotData {
    let points: [PlotPointN]
    let estimatedSlope: Double
    let estimatedIntercept: Double
    let backend: String
    let symbolicExpression: String?
    let symbolicDerivative: String?
    let freeSymbols: [String]
}

enum LineModelError: Error, CustomStringConvertible {
    case invalidEquation(String)
    case parseError(String)
    case unsupported(String)
    case nonLinear(Double)

    var description: String {
        switch self {
        case .invalidEquation(let text):
            return "Invalid equation: \(text)"
        case .parseError(let text):
            return "Parse error: \(text)"
        case .unsupported(let text):
            return "Unsupported feature: \(text)"
        case .nonLinear(let delta):
            return "Expression is not linear enough (delta=\(delta))."
        }
    }
}

final class ParserErrorCollector: BaseErrorListener {
    nonisolated(unsafe) private(set) var errors: [String] = []

    nonisolated override init() {
        super.init()
    }

    nonisolated override func syntaxError<T>(
        _ recognizer: Recognizer<T>,
        _ offendingSymbol: AnyObject?,
        _ line: Int,
        _ charPositionInLine: Int,
        _ msg: String,
        _ e: AnyObject?
    ) {
        errors.append("line \(line):\(charPositionInLine) \(msg)")
    }
}

struct LineExpressionModel {
    let expression: MathExpression

    var freeSymbolNames: [String] { expression.freeSymbolNames }
    var parameterNames: [String] { freeSymbolNames.filter { $0 != "x" } }

    static func parse(
        _ equation: String,
        functionRegistry: MathFunctionRegistry = .bundled
    ) throws -> LineExpressionModel {
        let rhs = try normalizedRHS(from: equation)
        let input = ANTLRInputStream(rhs)
        let lexer = LaTeXMathLexer(input)
        let lexerErrors = ParserErrorCollector()
        lexer.removeErrorListeners()
        lexer.addErrorListener(lexerErrors)

        let tokenStream = CommonTokenStream(lexer)
        try tokenStream.fill()
        var tokenTextByIndex: [Int: String] = [:]
        for token in tokenStream.getTokens() {
            let index = token.getTokenIndex()
            if index >= 0, let text = token.getText() {
                tokenTextByIndex[index] = text
            }
        }
        let parser = try LaTeXMathParser(tokenStream)
        let parserErrors = ParserErrorCollector()
        parser.removeErrorListeners()
        parser.addErrorListener(parserErrors)

        let root = try parser.prog()
        let allErrors = lexerErrors.errors + parserErrors.errors
        if !allErrors.isEmpty {
            throw LineModelError.parseError(allErrors.joined(separator: " | "))
        }

        let expression = try LaTeXMathExpressionBuilder(
            root: root,
            tokenTextByIndex: tokenTextByIndex,
            functionRegistry: functionRegistry
        ).build()
        return LineExpressionModel(expression: expression)
    }

    func sampleLine3D(
        parameters: [String: Double],
        xMin: Double,
        xMax: Double,
        sampleCount: Int
    ) throws -> LinePlotData {
        let missingParameters = parameterNames.filter { parameters[$0] == nil }
        if !missingParameters.isEmpty {
            throw LineModelError.unsupported(
                "missing parameter values: \(missingParameters.joined(separator: ", "))"
            )
        }

        // DrJit: vectorised GPU eval, handles non-linear expressions (sin, cos, poly, …)
        if let drjitPlot = try? sampleLine3DWithDrJit(
            parameters: parameters,
            xMin: xMin,
            xMax: xMax,
            sampleCount: sampleCount
        ) {
            return drjitPlot
        }
        // SymEngine: symbolic fallback — gives derivative info; linear-only
        #if os(macOS) || os(visionOS)
        if let symbolicPlot = try? sampleLine3DWithSymEngine(
            parameters: parameters,
            xMin: xMin,
            xMax: xMax,
            sampleCount: sampleCount
        ) {
            return symbolicPlot
        }
        #endif
        // Numeric: CPU fallback; handles nonlinear expressions without GPU acceleration.
        return try sampleLine3DNumeric(
            parameters: parameters,
            xMin: xMin,
            xMax: xMax,
            sampleCount: sampleCount
        )
    }

    private func sampleLine3DNumeric(
        parameters: [String: Double],
        xMin: Double,
        xMax: Double,
        sampleCount: Int
    ) throws -> LinePlotData {
        guard sampleCount >= 3 else {
            throw LineModelError.invalidEquation("sampleCount must be >= 3")
        }

        let evaluator = MathExpressionNumericEvaluator(expression: expression)

        var points: [PlotPointN] = []
        points.reserveCapacity(sampleCount)

        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleCount - 1)
            let x = xMin + (xMax - xMin) * t
            var variables = parameters
            variables["x"] = x
            let y = try evaluator.evaluate(variables: variables)
            points.append(PlotPointN(x: x, y: y, z: 0, t: 0, w: 1))
        }

        let dx = (xMax - xMin) / Double(sampleCount - 1)
        let slope = dx != 0 ? (points[1].y - points[0].y) / dx : 0
        let intercept = points[0].y - slope * points[0].x

        return LinePlotData(
            points: points,
            estimatedSlope: slope,
            estimatedIntercept: intercept,
            backend: "numeric",
            symbolicExpression: nil,
            symbolicDerivative: nil,
            freeSymbols: freeSymbolNames
        )
    }

    private static func normalizedRHS(from equation: String) throws -> String {
        let trimmed = equation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LineModelError.invalidEquation("Expression is empty")
        }

        if let equal = trimmed.firstIndex(of: "=") {
            let lhs = trimmed[..<equal].trimmingCharacters(in: .whitespaces)
            let rhs = trimmed[trimmed.index(after: equal)...]
                .trimmingCharacters(in: .whitespaces)
            guard !rhs.isEmpty else {
                throw LineModelError.invalidEquation("Right-hand side is empty")
            }
            if !lhs.isEmpty && lhs != "y" {
                throw LineModelError.invalidEquation("Expected left side to be y")
            }
            return String(rhs)
        }

        return trimmed
    }
}

struct MathExpressionNumericEvaluator {
    let expression: MathExpression

    func evaluate(variables: [String: Double]) throws -> Double {
        try evaluate(expression, variables: variables)
    }

    private func evaluate(
        _ expression: MathExpression,
        variables: [String: Double]
    ) throws -> Double {
        switch expression {
        case .number(let literal):
            guard let value = Double(literal) else {
                throw LineModelError.parseError("Invalid number: \(literal)")
            }
            return value
        case .variable(let name):
            guard let value = variables[name] else {
                throw LineModelError.unsupported("unbound identifier \(name)")
            }
            return value
        case .constant(.pi):
            return .pi
        case .unary(.negate, let value):
            return try -evaluate(value, variables: variables)
        case .binary(let operation, let lhs, let rhs):
            let left = try evaluate(lhs, variables: variables)
            let right = try evaluate(rhs, variables: variables)
            switch operation {
            case .add: return left + right
            case .subtract: return left - right
            case .multiply: return left * right
            case .divide: return left / right
            case .power: return Foundation.pow(left, right)
            }
        case .call(let function, let arguments):
            guard arguments.count == function.arity, let argument = arguments.first else {
                throw LineModelError.unsupported(
                    "function \(function.canonicalName) arity mismatch"
                )
            }
            let value = try evaluate(argument, variables: variables)
            return apply(function.id, to: value)
        }
    }

    private func apply(_ function: MathFunctionID, to value: Double) -> Double {
        switch function {
        case .absolute: value.magnitude
        case .cosine: Foundation.cos(value)
        case .exponential: Foundation.exp(value)
        case .logarithm: Foundation.log(value)
        case .sine: Foundation.sin(value)
        case .squareRoot: Foundation.sqrt(value)
        case .tangent: Foundation.tan(value)
        }
    }
}
