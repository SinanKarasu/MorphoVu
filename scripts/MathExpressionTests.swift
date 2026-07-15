@preconcurrency import Antlr4
import Foundation
import TektonParsers

@main
enum MathExpressionTests {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw TestFailure("Expected the path to MathFunctions.json")
        }

        let manifestURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let registry = try MathFunctionRegistry(data: Data(contentsOf: manifestURL))

        let sineAlias = try parse("\\xyz(0)", registry: registry)
        guard case .call(let sineFunction, let sineArguments) = sineAlias else {
            throw TestFailure("Expected \\xyz to parse as a function call")
        }
        try expect(sineFunction.id == .sine)
        try expect(sineArguments.count == 1)

        let logarithmAlias = try parse("\\ln{x}", registry: registry)
        guard case .call(let logFunction, _) = logarithmAlias else {
            throw TestFailure("Expected \\ln to parse as a function call")
        }
        try expect(logFunction.id == .logarithm)

        do {
            _ = try parse("\\notRegistered(x)", registry: registry)
            throw TestFailure("Unknown LaTeX function unexpectedly parsed")
        } catch LineModelError.unsupported(let message) {
            try expect(message.contains("Unknown function: \\notRegistered"))
        }
    }

    private static func parse(
        _ source: String,
        registry: MathFunctionRegistry
    ) throws -> MathExpression {
        let lexer = LaTeXMathLexer(ANTLRInputStream(source))
        let tokens = CommonTokenStream(lexer)
        try tokens.fill()

        var tokenTextByIndex: [Int: String] = [:]
        for token in tokens.getTokens() {
            let index = token.getTokenIndex()
            if index >= 0, let text = token.getText() {
                tokenTextByIndex[index] = text
            }
        }

        let parser = try LaTeXMathParser(tokens)
        return try LaTeXMathExpressionBuilder(
            root: parser.prog(),
            tokenTextByIndex: tokenTextByIndex,
            functionRegistry: registry
        ).build()
    }

    private static func expect(
        _ condition: @autoclosure () -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        guard condition() else {
            throw TestFailure("Expectation failed at \(file):\(line)")
        }
    }
}

// The production definition lives in LineExpressionModel.swift. Keeping this
// small test executable independent avoids linking the full application.
enum LineModelError: Error, CustomStringConvertible {
    case invalidEquation(String)
    case parseError(String)
    case unsupported(String)
    case nonLinear(Double)

    var description: String {
        switch self {
        case .invalidEquation(let text): "Invalid equation: \(text)"
        case .parseError(let text): "Parse error: \(text)"
        case .unsupported(let text): "Unsupported feature: \(text)"
        case .nonLinear(let delta): "Expression is not linear enough (delta=\(delta))."
        }
    }
}

private struct TestFailure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
