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

        let parameterized = try LineExpressionModel.parse(
            "y = a \\sin(b*x) + c^2",
            functionRegistry: registry
        )
        guard parameterized.parameterNames == ["a", "b", "c"] else {
            throw TestFailure(
                "Expected dynamic parameters a, b, c; received \(parameterized.parameterNames)"
            )
        }

        let parameterValues = ["a": 2.0, "b": 3.0, "c": -2.0]
        let parameterEvaluator = MathExpressionNumericEvaluator(
            expression: parameterized.expression
        )
        let parameterActual = try parameterEvaluator.evaluate(
            variables: parameterValues.merging(["x": 0.5]) { _, rhs in rhs }
        )
        let parameterExpected = 2 * Foundation.sin(1.5) + 4
        guard abs(parameterActual - parameterExpected) < 1e-12 else {
            throw TestFailure(
                "Expected \(parameterExpected), received \(parameterActual)"
            )
        }

        let plot = try parameterized.sampleLine3D(
            parameters: parameterValues,
            xMin: 0,
            xMax: 1,
            sampleCount: 5
        )
        guard plot.freeSymbols == ["a", "b", "c", "x"] else {
            throw TestFailure("Plot did not retain its free-symbol metadata")
        }
        guard abs(plot.points[0].y - 4) < 1e-5 else {
            throw TestFailure("Parameterized sample did not apply c²")
        }
    }
}

private struct TestFailure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
