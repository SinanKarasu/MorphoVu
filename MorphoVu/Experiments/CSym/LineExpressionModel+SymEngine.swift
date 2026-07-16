#if os(macOS) || os(visionOS)
import CPPSymEngine
import Foundation

extension LineExpressionModel {
    func sampleLine3DWithSymEngine(
        parameters: [String: Double],
        xMin: Double,
        xMax: Double,
        sampleCount: Int
    ) throws -> LinePlotData {
        guard sampleCount >= 3 else {
            throw LineModelError.invalidEquation("sampleCount must be >= 3")
        }

        let expression = try MathExpressionSymEngineBuilder(expression: expression).build()
        let derivative = try expression.differentiated(by: "x").expanded()
        let freeSymbols = try expression.freeSymbolNames()

        let y0 = try evaluate(expression, variables: variables(parameters, x: 0))
        let y1 = try evaluate(expression, variables: variables(parameters, x: 1))
        let y2 = try evaluate(expression, variables: variables(parameters, x: 2))

        let slope = y1 - y0
        let intercept = y0
        let linearResidual = abs((y2 - y1) - slope)
        if linearResidual > 1e-6 {
            throw LineModelError.nonLinear(linearResidual)
        }

        var points: [PlotPointN] = []
        points.reserveCapacity(sampleCount)

        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleCount - 1)
            let x = xMin + (xMax - xMin) * t
            let y = try evaluate(expression, variables: variables(parameters, x: x))
            points.append(PlotPointN(x: x, y: y, z: 0, t: 0, w: 1))
        }

        return LinePlotData(
            points: points,
            estimatedSlope: slope,
            estimatedIntercept: intercept,
            backend: "symengine",
            symbolicExpression: expression.description,
            symbolicDerivative: derivative.description,
            freeSymbols: freeSymbols
        )
    }

    private func evaluate(_ expression: Basic, variables: [String: Double]) throws -> Double {
        try expression.substituting(variables).asDouble()
    }

    private func variables(_ parameters: [String: Double], x: Double) -> [String: Double] {
        var variables = parameters
        variables["x"] = x
        return variables
    }
}

private struct MathExpressionSymEngineBuilder {
    let expression: MathExpression

    func build() throws -> Basic {
        try build(expression)
    }

    private func build(_ expression: MathExpression) throws -> Basic {
        switch expression {
        case .number(let literal):
            if !literal.contains("."),
               !literal.contains("e"),
               !literal.contains("E"),
               let integer = Int(literal) {
                return try Basic.integer(integer)
            }
            guard let value = Double(literal) else {
                throw LineModelError.parseError("Invalid number: \(literal)")
            }
            return try Basic.realDouble(value)
        case .variable(let name):
            return try Basic.symbol(name)
        case .constant(.pi):
            return try Basic.pi()
        case .unary(.negate, let value):
            return try build(value).negated()
        case .binary(let operation, let lhs, let rhs):
            let left = try build(lhs)
            let right = try build(rhs)
            switch operation {
            case .add: return try left + right
            case .subtract: return try left - right
            case .multiply: return try left * right
            case .divide: return try left / right
            case .power: return try left.pow(right)
            }
        case .call(let function, let arguments):
            guard arguments.count == function.arity, let argument = arguments.first else {
                throw LineModelError.unsupported(
                    "function \(function.canonicalName) arity mismatch"
                )
            }
            return try apply(function.id, to: build(argument))
        }
    }

    private func apply(_ function: MathFunctionID, to value: Basic) throws -> Basic {
        switch function {
        case .absolute: try Basic.abs(value)
        case .cosine: try Basic.cos(value)
        case .exponential: try Basic.exp(value)
        case .logarithm: try Basic.log(value)
        case .sine: try Basic.sin(value)
        case .squareRoot: try Basic.sqrt(value)
        case .tangent: try Basic.tan(value)
        }
    }
}
#endif
