// Dr.Jit Metal backend evaluation of backend-neutral math expressions.

import DrJitKit
import Foundation

extension LineExpressionModel {
    /// Evaluates the parsed expression on the GPU for evenly-spaced x values.
    func sampleLine3DWithDrJit(
        a: Double,
        b: Double,
        xMin: Double,
        xMax: Double,
        sampleCount: Int
    ) throws -> LinePlotData {
        guard sampleCount >= 3 else {
            throw LineModelError.invalidEquation("sampleCount must be >= 3")
        }

        JITContext.initMetal()

        let xArray = JITContext.linspace(Float(xMin), Float(xMax), count: sampleCount)
        let variables: [String: JITArray] = [
            "x": xArray,
            "a": JITContext.full(Float(a), count: sampleCount),
            "b": JITContext.full(Float(b), count: sampleCount),
        ]

        let builder = MathExpressionDrJitBuilder(expression: expression, count: sampleCount)
        let yValues = try builder.build(variables: variables).evaluate()

        guard yValues.count == sampleCount else {
            throw LineModelError.parseError(
                "DrJit evaluation returned \(yValues.count) values, expected \(sampleCount)"
            )
        }

        var points: [PlotPointN] = []
        points.reserveCapacity(sampleCount)
        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleCount - 1)
            let x = xMin + (xMax - xMin) * t
            points.append(PlotPointN(x: x, y: Double(yValues[i]), z: 0, t: 0, w: 1))
        }

        let dx = (xMax - xMin) / Double(sampleCount - 1)
        let slope = dx > 0 ? (Double(yValues[1]) - Double(yValues[0])) / dx : 0
        let intercept = Double(yValues[0])

        return LinePlotData(
            points: points,
            estimatedSlope: slope,
            estimatedIntercept: intercept,
            backend: "drjit/metal",
            symbolicExpression: nil,
            symbolicDerivative: nil,
            freeSymbols: []
        )
    }
}

private struct MathExpressionDrJitBuilder {
    let expression: MathExpression
    let count: Int

    func build(variables: [String: JITArray]) throws -> JITArray {
        try build(expression, variables: variables)
    }

    private func build(
        _ expression: MathExpression,
        variables: [String: JITArray]
    ) throws -> JITArray {
        switch expression {
        case .number(let literal):
            guard let value = Float(literal) else {
                throw LineModelError.parseError("Invalid number: \(literal)")
            }
            return scalar(value)
        case .variable(let name):
            guard let value = variables[name] else {
                throw LineModelError.unsupported("unbound identifier \(name)")
            }
            return value
        case .constant(.pi):
            return scalar(.pi)
        case .unary(.negate, let value):
            return try -build(value, variables: variables)
        case .binary(let operation, let lhs, let rhs):
            let left = try build(lhs, variables: variables)
            let right = try build(rhs, variables: variables)
            switch operation {
            case .add: return left + right
            case .subtract: return left - right
            case .multiply: return left * right
            case .divide: return left / right
            case .power:
                // a^b = exp2(log2(a) * b), valid for positive a.
                return (left.log2() * right).exp2()
            }
        case .call(let function, let arguments):
            guard arguments.count == function.arity, let argument = arguments.first else {
                throw LineModelError.unsupported(
                    "function \(function.canonicalName) arity mismatch"
                )
            }
            return try apply(
                function.id,
                to: build(argument, variables: variables)
            )
        }
    }

    private func apply(_ function: MathFunctionID, to value: JITArray) throws -> JITArray {
        switch function {
        case .absolute:
            return value.abs()
        case .cosine:
            return value.cos()
        case .exponential:
            return (value * scalar(Float(M_LOG2E))).exp2()
        case .logarithm:
            return value.log2() * scalar(Float(M_LN2))
        case .sine:
            return value.sin()
        case .squareRoot:
            return value.sqrt()
        case .tangent:
            return value.sin() / value.cos()
        }
    }

    private func scalar(_ value: Float) -> JITArray {
        JITContext.full(value, count: count)
    }
}
