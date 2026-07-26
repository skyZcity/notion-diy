import Foundation

public enum DesignSwiftUIGenerator {
    public static func generate(
        document: DesignDocument,
        device: DesignPreviewDevice = .phone,
        library: [DesignComponent] = []
    ) -> String {
        let presented = DesignComponentResolver.presentationDocument(
            document,
            device: device,
            library: library
        )
        let structName = swiftStructName(from: presented.name)
        let root = presented.root
        var lines: [String] = [
            "import SwiftUI",
            "",
            "struct \(structName): View {",
            "    var body: some View {",
            "        ZStack(alignment: .topLeading) {",
        ]
        lines.append(contentsOf: emitNode(root, indent: "            "))
        lines.append(contentsOf: [
            "        }",
            "        .frame(width: \(formatNumber(root.width)), height: \(formatNumber(root.height)))",
            "    }",
            "}",
        ])
        return lines.joined(separator: "\n") + "\n"
    }

    private static func emitNode(_ node: DesignNode, indent: String) -> [String] {
        switch node.type {
        case .frame:
            return emitFrame(node, indent: indent)
        case .rect:
            return emitRect(node, indent: indent)
        case .text:
            return emitText(node, indent: indent)
        case .instance:
            return []
        }
    }

    private static func emitFrame(_ node: DesignNode, indent: String) -> [String] {
        var lines: [String] = []
        if let fill = node.fill {
            lines.append("\(indent)\(swiftFillView(fill))")
            lines.append("\(indent)    .frame(width: \(formatNumber(node.width)), height: \(formatNumber(node.height)))")
            lines.append(contentsOf: appendOpacityAndStrokeModifiers(node, indent: indent + "    "))
            lines.append("\(indent)    .offset(x: \(formatNumber(node.x)), y: \(formatNumber(node.y)))")
        }
        for child in node.children {
            lines.append(contentsOf: emitNode(child, indent: indent))
        }
        return lines
    }

    private static func emitRect(_ node: DesignNode, indent: String) -> [String] {
        let shape = (node.cornerRadius ?? 0) > 0 ? "RoundedRectangle(cornerRadius: \(formatNumber(node.cornerRadius ?? 0)))" : "Rectangle()"
        var lines = [
            "\(indent)\(shape)",
            "\(indent)    .fill(\(swiftColorExpression(node.fill)))",
            "\(indent)    .frame(width: \(formatNumber(node.width)), height: \(formatNumber(node.height)))",
        ]
        lines.append(contentsOf: appendOpacityAndStrokeModifiers(node, indent: indent + "    "))
        lines.append("\(indent)    .offset(x: \(formatNumber(node.x)), y: \(formatNumber(node.y)))")
        return lines
    }

    private static func emitText(_ node: DesignNode, indent: String) -> [String] {
        let content = escapeSwiftString(node.text ?? "")
        let fontSize = node.fontSize ?? 16
        let weight = swiftFontWeight(node.fontWeight)
        var lines = [
            "\(indent)Text(\"\(content)\")",
            "\(indent)    .font(.system(size: \(formatNumber(fontSize)), weight: \(weight)))",
        ]
        if let fill = node.fill {
            lines.append("\(indent)    .foregroundStyle(\(swiftColorExpression(fill)))")
        }
        if let align = node.textAlign {
            lines.append("\(indent)    .multilineTextAlignment(\(swiftTextAlignment(align)))")
        }
        let frameAlignment = swiftFrameAlignment(node.textAlign)
        lines.append("\(indent)    .frame(width: \(formatNumber(node.width)), height: \(formatNumber(node.height)), alignment: \(frameAlignment))")
        lines.append(contentsOf: appendOpacityAndStrokeModifiers(node, indent: indent + "    ", strokeAsBorder: false))
        lines.append("\(indent)    .offset(x: \(formatNumber(node.x)), y: \(formatNumber(node.y)))")
        return lines
    }

    private static func swiftFontWeight(_ raw: String?) -> String {
        guard let raw else { return ".regular" }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "100", "ultralight": return ".ultraLight"
        case "200", "thin": return ".thin"
        case "300", "light": return ".light"
        case "400", "normal", "regular": return ".regular"
        case "500", "medium": return ".medium"
        case "600", "semibold": return ".semibold"
        case "700", "bold": return ".bold"
        case "800", "heavy": return ".heavy"
        case "900", "black": return ".black"
        default: return ".regular"
        }
    }

    private static func swiftTextAlignment(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "center", "centre", "middle": return ".center"
        case "right", "end": return ".trailing"
        case "justify": return ".leading"
        default: return ".leading"
        }
    }

    private static func swiftFrameAlignment(_ raw: String?) -> String {
        switch (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "center", "centre", "middle": return ".center"
        case "right", "end": return ".trailing"
        default: return ".topLeading"
        }
    }

    private static func appendOpacityAndStrokeModifiers(
        _ node: DesignNode,
        indent: String,
        strokeAsBorder: Bool = true
    ) -> [String] {
        var lines: [String] = []
        if let opacity = node.opacity {
            lines.append("\(indent).opacity(\(formatNumber(min(max(opacity, 0), 1))))")
        }
        if strokeAsBorder, let stroke = node.stroke, !stroke.isEmpty {
            let width = node.strokeWidth ?? 1
            lines.append("\(indent).overlay(")
            lines.append("\(indent)    RoundedRectangle(cornerRadius: \(formatNumber(node.cornerRadius ?? 0)))")
            lines.append("\(indent)        .stroke(\(swiftColorExpression(stroke)), lineWidth: \(formatNumber(max(width, 0))))")
            lines.append("\(indent))")
        }
        return lines
    }

    private static func swiftFillView(_ fill: String) -> String {
        "Rectangle().fill(\(swiftColorExpression(fill)))"
    }

    private static func swiftColorExpression(_ fill: String?) -> String {
        guard let fill, !fill.isEmpty else {
            return "Color.clear"
        }
        if fill.hasPrefix("#"), let components = hexRGBComponents(fill) {
            return "Color(red: \(formatNumber(components.red)), green: \(formatNumber(components.green)), blue: \(formatNumber(components.blue)))"
        }
        return "Color.clear"
    }

    private static func swiftStructName(from name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = trimmed.split { !$0.isLetter && !$0.isNumber }
        let parts = words.map { part -> String in
            let s = String(part)
            guard let first = s.first else { return "" }
            return String(first).uppercased() + s.dropFirst()
        }.filter { !$0.isEmpty }
        let base = parts.joined()
        return base.isEmpty ? "GeneratedScreen" : "\(base)View"
    }

    private static func escapeSwiftString(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    private static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(value)
    }

    private static func hexRGBComponents(_ hex: String) -> (red: Double, green: Double, blue: Double)? {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        guard value.count == 6, let int = UInt64(value, radix: 16) else {
            return nil
        }
        let red = Double((int >> 16) & 0xFF) / 255
        let green = Double((int >> 8) & 0xFF) / 255
        let blue = Double(int & 0xFF) / 255
        return (red, green, blue)
    }
}
