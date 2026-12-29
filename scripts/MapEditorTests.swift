@testable import MorphoVu
import Foundation
import MathInputCore

/// Types maps the way a person would, and compares the DiffLang text that comes out.
@main
@MainActor
struct MapEditorTests {
    static func main() throws {
        // Text → keyboard structure → text. The parentheses are the ones that are needed.
        for (text, expected) in [
            ("x^2 - y^2", "x^2 - y^2"), ("(0.8 + 0.3*cos(v))*cos(u)", "(0.8 + 0.3*cos(v))*cos(u)"),
            ("2*3*u", "2*3*u"), ("(u + v)^2/(u - v)", "(u + v)^2/(u - v)"), ("-x^2", "-x^2"), ("(-x)^2", "(-x)^2"),
            ("a - (b - c)", "a - (b - c)"), ("2^-u", "2^(-u)"), ("sqrt(1 - u^2)*2", "sqrt(1 - u^2)*2"),
            ("(u/v)^2", "(u/v)^2"), ("1/(2*pi)", "1/(2*π)"), ("(2^u)^v", "(2^u)^v"), ("x*-y", "x*(-y)"),
        ] {
            let written = try MapNotation.text(MapNotation.document(text))
            require(written == expected, "\(text) became \(written)")
        }
        for example in MapExample.allCases {
            for text in example.texts {
                let once = try MapNotation.text(MapNotation.document(text))
                require(try MapNotation.text(MapNotation.document(once)) == once, "\(text) is not stable")
            }
        }

        for (keys, expected) in [
            ("sin(u)", "sin(u)"), ("sinhv)", "sinh(v)"), ("2sinu)cosv)", "2*sin(u)*cos(v)"), ("atanu", "atan(u)"),
            ("uv", "u*v"), ("12.5u", "12.5*u"), ("u/2", "u/2"), ("12/34", "12/34"), ("2pi", "2*π"), ("-u^2", "-u^2"),
            ("(u+v)^2", "(u + v)^2"), ("sqrt1-u^2", "sqrt(1 - u^2)"), ("expu+1)+v", "exp(u + 1) + v"), ("absu)", "abs(u)"),
        ] {
            let editor = empty()
            keys.forEach { require(editor.type($0), "\($0) is not a key") }
            let text = try MapNotation.text(editor.documents[.z]!)
            require(text == expected, "\(keys) gave \(text), not \(expected)")
        }

        let editor = empty()
        _ = editor.type("u"); editor.square(); _ = editor.type("+"); editor.square(); _ = editor.type("v")
        require(try MapNotation.text(editor.documents[.z]!) == "u^2 + v^2", "the square key")
        editor.clear(); _ = editor.type("u"); _ = editor.type("^"); editor.deleteBackward()
        require(try MapNotation.text(editor.documents[.z]!) == "u", "deleting an empty exponent must keep the base")
        "/2+sin(v)^2".forEach { _ = editor.type($0) }
        for _ in 0..<40 { editor.deleteBackward() }
        require(editor.documents[.z]!.root.nodes.isEmpty, "deleting must empty the formula")
        refuse(editor, "z")
        _ = editor.type("u"); _ = editor.type("+")
        refuse(editor, "not finished")
        _ = editor.type("q")
        refuse(editor, "q")

        // New names of the coordinates reach every formula.
        let torus = MapEditorState(.torus)
        torus.coordinates = .θφ
        let program = try torus.program()
        require(program.contains("chart θφ on S coordinates (θ in (0, 2*π), φ in (0, 2*π))"), program)
        require(program.contains("0.3*sin(φ)") && !program.contains("cos(v)"), program)
        _ = try torus.input()
        print(program)
        print("Map editor tests passed")
    }

    private static func empty() -> MapEditorState {
        let editor = MapEditorState(.torus)
        editor.focus = .z
        editor.clear()
        return editor
    }

    private static func refuse(_ editor: MapEditorState, _ text: String) {
        do {
            let input = try editor.input()
            _ = try FormulaSolid(input)
        } catch {
            require(error.localizedDescription.contains(text), error.localizedDescription)
            print("refused: \(error.localizedDescription)")
            return
        }
        fatalError("must be refused: \(text)")
    }

    private static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) {
        if (try? condition()) != true { fatalError(message) }
    }
}
