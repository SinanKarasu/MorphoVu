import Foundation
@testable import MorphoVu

@main
enum MorphoVuExpressionIntegrationTests {
    @MainActor
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw TestFailure("Expected the path to MathFunctions.json")
        }

        let manifestURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let registry = try MathFunctionRegistry(data: Data(contentsOf: manifestURL))
        let model = try LineExpressionModel.parse(
            "y = \\xyz(x) + \\ln{1} + \\sqrt{4} + \\abs{-3}",
            functionRegistry: registry
        )
        let evaluator = MathExpressionNumericEvaluator(expression: model.expression)
        let actual = try evaluator.evaluate(variables: ["x": 0.5])
        let expected = Foundation.sin(0.5) + Foundation.log(1) + Foundation.sqrt(4) + 3

        guard abs(actual - expected) < 1e-12 else {
            throw TestFailure("Expected \(expected), received \(actual)")
        }
    }
}

private struct TestFailure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
