import Foundation

@main
enum MathFunctionRegistryTests {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw TestFailure("Expected the path to MathFunctions.json")
        }

        let manifestURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let registry = try MathFunctionRegistry(data: Data(contentsOf: manifestURL))

        let sine = try registry.resolve(latexName: "\\sin", arity: 1)
        let sineAlias = try registry.resolve(latexName: "\\xyz", arity: 1)
        let logarithmAlias = try registry.resolve(latexName: "\\ln", arity: 1)
        let squareRoot = try registry.resolve(latexName: "\\sqrt", arity: 1)

        try expect(sine.id == .sine)
        try expect(sineAlias.id == .sine)
        try expect(logarithmAlias.id == .logarithm)
        try expect(squareRoot.id == .squareRoot)

        do {
            _ = try registry.resolve(latexName: "\\notRegistered", arity: 1)
            throw TestFailure("Unknown function unexpectedly resolved")
        } catch MathFunctionRegistryError.unknownFunction("\\notRegistered") {
            // Expected.
        }

        do {
            _ = try registry.resolve(latexName: "\\sin", arity: 2)
            throw TestFailure("Arity mismatch unexpectedly resolved")
        } catch MathFunctionRegistryError.arityMismatch("\\sin", 1, 2) {
            // Expected.
        }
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

private struct TestFailure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
