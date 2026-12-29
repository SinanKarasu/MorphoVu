import MathInputCore
import SwiftUI

/// Draws a structured formula the way it is written on paper, with the cursor in it.
/// A tap puts the cursor behind what was tapped.
struct MapFormulaView: View {
    let document: MathInputDocument
    let isEditing: Bool
    let size: CGFloat
    let place: (MathInputPosition) -> Void

    var body: some View {
        MapSlotView(slot: document.root, path: .root, cursor: isEditing ? document.cursor : nil, size: size, place: place)
            .accessibilityElement(children: .ignore)
            .accessibilityValue((try? MapNotation.text(document)) ?? "unfinished")
    }
}

private struct MapSlotView: View {
    let slot: MathInputSlot
    let path: MathInputSlotPath
    let cursor: MathInputPosition?
    let size: CGFloat
    let place: (MathInputPosition) -> Void

    private func hasCursor(at offset: Int) -> Bool { cursor?.slotPath == path && cursor?.offset == offset }

    var body: some View {
        if slot.nodes.isEmpty {
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                .frame(width: 0.7 * size, height: size)
                .overlay { if hasCursor(at: 0) { caret } }
                .contentShape(Rectangle())
                .onTapGesture { place(MathInputPosition(slotPath: path, offset: 0)) }
        } else {
            HStack(spacing: 0) {
                ForEach(Array(slot.nodes.enumerated()), id: \.element.id) { index, node in
                    MapNodeView(node: node, path: path, cursor: cursor, size: size, place: place)
                        .overlay(alignment: .leading) { if index == 0, hasCursor(at: 0) { caret.offset(x: -1) } }
                        .overlay(alignment: .trailing) { if hasCursor(at: index + 1) { caret.offset(x: 1) } }
                        .contentShape(Rectangle())
                        .onTapGesture { place(MathInputPosition(slotPath: path, offset: index + 1)) }
                }
            }
        }
    }

    private var caret: some View {
        Rectangle().fill(MorphoTheme.accent).frame(width: 2, height: 1.15 * size)
    }
}

private struct MapNodeView: View {
    let node: MathInputNode
    let path: MathInputSlotPath
    let cursor: MathInputPosition?
    let size: CGFloat
    let place: (MathInputPosition) -> Void

    private func slot(_ template: MathInputTemplate, _ index: Int, scale: CGFloat = 1) -> some View {
        MapSlotView(slot: template.slots[index],
                    path: MathInputSlotPath(steps: path.steps + [MathInputPathStep(templateNodeID: node.id, slotIndex: index)]),
                    cursor: cursor, size: scale * size, place: place)
    }

    private func upright(_ text: String) -> Text { Text(text).font(.system(size: size, design: .serif)) }

    var body: some View {
        switch node.content {
        case .literal(let digits): upright(digits)
        case .identifier(let name): upright(name).italic()
        case .symbol(let id):
            let isOperator = id != "constant.pi"
            upright(MapNotation.symbols[id]?.shown ?? id.rawValue).padding(.horizontal, isOperator ? 0.2 * size : 0)
        case .template(let template): structure(template)
        }
    }

    @ViewBuilder
    private func structure(_ template: MathInputTemplate) -> some View {
        switch template.id {
        case "arithmetic.fraction":
            VStack(spacing: 0.1 * size) {
                slot(template, 0, scale: 0.85)
                slot(template, 1, scale: 0.85)
                    .padding(.top, 0.1 * size)
            }
            .padding(.horizontal, 0.15 * size)
            .overlay {
                // Between the two, wherever their heights put it.
                VStack(spacing: 0.1 * size) {
                    slot(template, 0, scale: 0.85).hidden()
                    slot(template, 1, scale: 0.85).hidden().padding(.top, 0.1 * size)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .top) { Rectangle().frame(height: 1) }
                }
                .allowsHitTesting(false)
            }
            .padding(.horizontal, 0.1 * size)
        case "arithmetic.power":
            HStack(spacing: 0.05 * size) {
                slot(template, 0)
                slot(template, 1, scale: 0.7).padding(.bottom, 0.75 * size)
            }
        case "group.parentheses": parentheses(slot(template, 0))
        case MapNotation.function("sqrt"):
            slot(template, 0)
                .padding(.leading, 0.75 * size).padding(.top, 0.2 * size).padding(.trailing, 0.1 * size)
                .overlay { RadicalSign(size: size).stroke(lineWidth: 1.2).allowsHitTesting(false) }
        case MapNotation.function("abs"):
            slot(template, 0).padding(.horizontal, 0.25 * size)
                .overlay {
                    HStack { Rectangle().frame(width: 1.2); Spacer(minLength: 0); Rectangle().frame(width: 1.2) }
                        .padding(.horizontal, 0.08 * size).allowsHitTesting(false)
                }
        default:
            HStack(spacing: 0.05 * size) {
                upright(MapNotation.functionName(template.id) ?? template.id.rawValue)
                parentheses(slot(template, 0))
            }
            .padding(.leading, 0.12 * size)
        }
    }

    private func parentheses(_ content: some View) -> some View {
        content.padding(.horizontal, 0.35 * size)
            .overlay { Parentheses(width: 0.2 * size).stroke(lineWidth: 1.2).allowsHitTesting(false) }
    }
}

/// Both parentheses, as tall as what they enclose.
private struct Parentheses: Shape {
    let width: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (edge, side) in [(rect.minX + 0.4 * width, CGFloat(1)), (rect.maxX - 0.4 * width, -1)] {
            path.move(to: CGPoint(x: edge + side * width, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: edge + side * width, y: rect.maxY),
                              control: CGPoint(x: edge - side * width, y: rect.midY))
        }
        return path
    }
}

private struct RadicalSign: Shape {
    let size: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 0.1 * size, y: rect.midY + 0.1 * size))
        path.addLine(to: CGPoint(x: rect.minX + 0.25 * size, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + 0.42 * size, y: rect.maxY - 0.05 * size))
        path.addLine(to: CGPoint(x: rect.minX + 0.65 * size, y: rect.minY + 0.08 * size))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 0.08 * size))
        return path
    }
}
