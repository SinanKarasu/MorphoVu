import MathInputCore
import SwiftUI

/// The keys for entering a map. They send the same commands as the Keyboard Lab, so a
/// key, a tap and a stylus can never mean different things.
struct MapKeyboard: View {
    let editor: MapEditorState
    let build: () -> Void

    private struct Key: Identifiable {
        let id: String
        var label: String?
        var symbol: String?
        var help: String?
        var isMain = false
        let action: () -> Void
    }

#if os(visionOS)
    // Apple asks for 60 points between targets that are chosen by looking.
    private let keySize = CGSize(width: 64, height: 52), gap: CGFloat = 8
#else
    private let keySize = CGSize(width: 54, height: 28), gap: CGFloat = 5
#endif

    var body: some View {
#if os(visionOS)
        HStack(alignment: .top, spacing: 24) {
            block(functionKeys)
            block(numberKeys)
        }
        .padding(20)
#else
        VStack(spacing: 2 * gap) {
            block(functionKeys)
            block(numberKeys)
        }
#endif
    }

    private func block(_ rows: [[Key]]) -> some View {
        Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(rows.indices, id: \.self) { row in
                GridRow { ForEach(rows[row]) { button($0) } }
            }
        }
    }

    private func button(_ key: Key) -> some View {
        Button(action: key.action) {
            Group {
                if let symbol = key.symbol { Image(systemName: symbol) } else { Text(key.label ?? key.id) }
            }
            .font(.system(size: keySize.height * 0.42, design: key.id.count == 1 ? .serif : .default))
            .minimumScaleFactor(0.6).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: keySize.height)
            .background(key.isMain ? AnyShapeStyle(MorphoTheme.accent.opacity(0.75)) : AnyShapeStyle(.quaternary),
                        in: RoundedRectangle(cornerRadius: keySize.height / 5))
            .contentShape(RoundedRectangle(cornerRadius: keySize.height / 5))
        }
        .buttonStyle(.plain)
#if os(visionOS)
        .buttonBorderShape(.roundedRectangle(radius: keySize.height / 5))
        .frame(width: keySize.width)
#else
        .frame(minWidth: 44, maxWidth: .infinity)
#endif
        .help(key.help ?? key.id)
        .accessibilityLabel(key.help ?? key.id)
    }

    private func function(_ name: String) -> Key {
        Key(id: name) { editor.perform(.insertTemplate(MapNotation.function(name))) }
    }

    private func digit(_ digit: String) -> Key { Key(id: digit) { editor.perform(.insertLiteral(digit)) } }

    private func sign(_ id: MathSymbolID, _ help: String) -> Key {
        Key(id: MapNotation.symbols[id]!.shown, help: help) { editor.perform(.insertSymbol(id)) }
    }

    private func variable(_ index: Int) -> Key {
        let name = editor.coordinates.names[index]
        return Key(id: name) { editor.perform(.insertIdentifier(name)) }
    }

    private var functionKeys: [[Key]] {
        [[variable(0), variable(1), sign("constant.pi", "pi"),
          Key(id: "( )", help: "Parentheses") { editor.perform(.insertTemplate("group.parentheses")) },
          Key(id: "sqrt", symbol: "x.squareroot", help: "Square root") { editor.perform(.insertTemplate(MapNotation.function("sqrt"))) }],
         [function("sin"), function("cos"), function("tan"),
          Key(id: "x²", help: "Square") { editor.square() },
          Key(id: "xⁿ", help: "Power") { editor.wrap(in: "arithmetic.power") }],
         [function("exp"), function("log"), function("sinh"), function("cosh"), function("tanh")],
         [function("asin"), function("acos"), function("atan"),
          Key(id: "|x|", help: "Absolute value") { editor.perform(.insertTemplate(MapNotation.function("abs"))) },
          Key(id: "clear", symbol: "xmark", help: "Clear this formula") { editor.clear() }]]
    }

    private var numberKeys: [[Key]] {
        [[digit("7"), digit("8"), digit("9"),
          Key(id: "÷", help: "Fraction") { editor.wrap(in: "arithmetic.fraction") },
          Key(id: "delete", symbol: "delete.left", help: "Delete") { editor.deleteBackward() }],
         [digit("4"), digit("5"), digit("6"), sign("arithmetic.multiply", "Times"),
          Key(id: "left", symbol: "arrow.left", help: "Left") { editor.perform(.move(.left)) }],
         [digit("1"), digit("2"), digit("3"), sign("arithmetic.subtract", "Minus"),
          Key(id: "right", symbol: "arrow.right", help: "Right") { editor.perform(.move(.right)) }],
         [digit("0"), digit("."), sign("arithmetic.add", "Plus"),
          Key(id: "next", symbol: "arrow.right.to.line", help: "Next formula") { editor.moveFocus(by: 1) },
          Key(id: "Build", help: "Build the surface", isMain: true, action: build)]]
    }
}
