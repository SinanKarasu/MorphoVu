import Foundation

enum MathFunctionID: String, Codable, CaseIterable, Sendable {
    case absolute = "abs"
    case cosine = "cos"
    case exponential = "exp"
    case logarithm = "log"
    case sine = "sin"
    case squareRoot = "sqrt"
    case tangent = "tan"
}

struct ResolvedMathFunction: Equatable, Sendable {
    let id: MathFunctionID
    let canonicalName: String
    let arity: Int
}

struct MathFunctionRegistry: Sendable {
    private static let supportedSchemaVersion = 1

    private let functionsByLaTeXName: [String: ResolvedMathFunction]

    init(data: Data) throws {
        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: data)
        } catch {
            throw MathFunctionRegistryError.invalidManifest(error.localizedDescription)
        }

        guard manifest.schemaVersion == Self.supportedSchemaVersion else {
            throw MathFunctionRegistryError.unsupportedSchemaVersion(manifest.schemaVersion)
        }
        guard !manifest.functions.isEmpty else {
            throw MathFunctionRegistryError.invalidManifest("No functions are defined")
        }

        var canonicalNames = Set<String>()
        var table: [String: ResolvedMathFunction] = [:]

        for definition in manifest.functions {
            guard definition.arity > 0 else {
                throw MathFunctionRegistryError.invalidArity(
                    canonicalName: definition.canonicalName.rawValue,
                    arity: definition.arity
                )
            }
            guard canonicalNames.insert(definition.canonicalName.rawValue).inserted else {
                throw MathFunctionRegistryError.duplicateCanonicalName(
                    definition.canonicalName.rawValue
                )
            }
            guard !definition.latexNames.isEmpty else {
                throw MathFunctionRegistryError.invalidManifest(
                    "Function \(definition.canonicalName.rawValue) has no LaTeX names"
                )
            }

            let resolved = ResolvedMathFunction(
                id: definition.canonicalName,
                canonicalName: definition.canonicalName.rawValue,
                arity: definition.arity
            )
            for latexName in definition.latexNames {
                guard Self.isValidLaTeXFunctionName(latexName) else {
                    throw MathFunctionRegistryError.invalidLaTeXName(latexName)
                }
                guard table[latexName] == nil else {
                    throw MathFunctionRegistryError.duplicateLaTeXName(latexName)
                }
                table[latexName] = resolved
            }
        }

        functionsByLaTeXName = table
    }

    func resolve(latexName: String, arity: Int) throws -> ResolvedMathFunction {
        guard let function = functionsByLaTeXName[latexName] else {
            throw MathFunctionRegistryError.unknownFunction(latexName)
        }
        guard function.arity == arity else {
            throw MathFunctionRegistryError.arityMismatch(
                latexName: latexName,
                expected: function.arity,
                actual: arity
            )
        }
        return function
    }

    static let bundled: MathFunctionRegistry = {
        guard let url = Bundle.main.url(
            forResource: "MathFunctions",
            withExtension: "json",
            subdirectory: "Experiments/CSym"
        ) ?? Bundle.main.url(forResource: "MathFunctions", withExtension: "json") else {
            fatalError("MathFunctions.json is missing from the application bundle")
        }

        do {
            return try MathFunctionRegistry(data: Data(contentsOf: url))
        } catch {
            fatalError("Unable to load MathFunctions.json: \(error)")
        }
    }()

    static func prepareForLaunch() {
        _ = bundled
    }

    private static func isValidLaTeXFunctionName(_ name: String) -> Bool {
        guard name.first == "\\" else { return false }
        let command = name.dropFirst()
        return !command.isEmpty && command.allSatisfy(\.isLetter)
    }
}

private extension MathFunctionRegistry {
    struct Manifest: Decodable {
        let schemaVersion: Int
        let functions: [FunctionDefinition]
    }

    struct FunctionDefinition: Decodable {
        let canonicalName: MathFunctionID
        let latexNames: [String]
        let arity: Int
    }
}

enum MathFunctionRegistryError: Error, CustomStringConvertible, Equatable, LocalizedError {
    case arityMismatch(latexName: String, expected: Int, actual: Int)
    case duplicateCanonicalName(String)
    case duplicateLaTeXName(String)
    case invalidArity(canonicalName: String, arity: Int)
    case invalidLaTeXName(String)
    case invalidManifest(String)
    case unknownFunction(String)
    case unsupportedSchemaVersion(Int)

    var description: String {
        switch self {
        case .arityMismatch(let name, let expected, let actual):
            return "Function \(name) expects \(expected) argument(s), received \(actual)"
        case .duplicateCanonicalName(let name):
            return "Duplicate canonical function name: \(name)"
        case .duplicateLaTeXName(let name):
            return "Duplicate LaTeX function name: \(name)"
        case .invalidArity(let name, let arity):
            return "Function \(name) has invalid arity \(arity)"
        case .invalidLaTeXName(let name):
            return "Invalid LaTeX function name: \(name)"
        case .invalidManifest(let reason):
            return "Invalid function manifest: \(reason)"
        case .unknownFunction(let name):
            return "Unknown function: \(name)"
        case .unsupportedSchemaVersion(let version):
            return "Unsupported function manifest schema version: \(version)"
        }
    }

    var errorDescription: String? {
        description
    }
}
