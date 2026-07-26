import Foundation

public enum DesignReactGenerator {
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
        let componentName = reactComponentName(from: presented.name)
        let root = presented.root
        var lines: [String] = [
            "import React from \"react\";",
            "",
            "export function \(componentName)() {",
            "  return (",
            "    <div",
            "      style={{",
            "        position: \"relative\",",
            "        width: \(formatNumber(root.width)),",
            "        height: \(formatNumber(root.height)),",
            reactBackgroundStyle(root.fill, indent: "        "),
            "      }}",
            "    >",
        ]
        for child in root.children {
            lines.append(contentsOf: emitNode(child, indent: "      "))
        }
        lines.append(contentsOf: [
            "    </div>",
            "  );",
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
        var lines = [
            "\(indent)<div",
            "\(indent)  style={{",
            "\(indent)    position: \"absolute\",",
            "\(indent)    left: \(formatNumber(node.x)),",
            "\(indent)    top: \(formatNumber(node.y)),",
            "\(indent)    width: \(formatNumber(node.width)),",
            "\(indent)    height: \(formatNumber(node.height)),",
        ]
        if let fill = node.fill {
            lines.append(reactBackgroundStyle(fill, indent: indent + "    "))
        }
        if let radius = node.cornerRadius, radius > 0 {
            lines.append("\(indent)    borderRadius: \(formatNumber(radius)),")
        }
        lines.append(contentsOf: reactOpacityAndStrokeStyleLines(node, indent: indent + "    "))
        lines.append("\(indent)  }}")
        lines.append("\(indent)>")
        for child in node.children {
            lines.append(contentsOf: emitNode(child, indent: indent + "  "))
        }
        lines.append("\(indent)</div>")
        return lines
    }

    private static func emitRect(_ node: DesignNode, indent: String) -> [String] {
        var lines = [
            "\(indent)<div",
            "\(indent)  style={{",
            "\(indent)    position: \"absolute\",",
            "\(indent)    left: \(formatNumber(node.x)),",
            "\(indent)    top: \(formatNumber(node.y)),",
            "\(indent)    width: \(formatNumber(node.width)),",
            "\(indent)    height: \(formatNumber(node.height)),",
        ]
        if let fill = node.fill {
            lines.append(reactBackgroundStyle(fill, indent: indent + "    "))
        }
        if let radius = node.cornerRadius, radius > 0 {
            lines.append("\(indent)    borderRadius: \(formatNumber(radius)),")
        }
        lines.append(contentsOf: reactOpacityAndStrokeStyleLines(node, indent: indent + "    "))
        lines.append("\(indent)  }}")
        lines.append("\(indent)/>")
        return lines
    }

    private static func emitText(_ node: DesignNode, indent: String) -> [String] {
        let content = escapeJSString(node.text ?? "")
        let fontSize = node.fontSize ?? 16
        var lines = [
            "\(indent)<div",
            "\(indent)  style={{",
            "\(indent)    position: \"absolute\",",
            "\(indent)    left: \(formatNumber(node.x)),",
            "\(indent)    top: \(formatNumber(node.y)),",
            "\(indent)    width: \(formatNumber(node.width)),",
            "\(indent)    height: \(formatNumber(node.height)),",
            "\(indent)    fontSize: \(formatNumber(fontSize)),",
        ]
        if let weight = node.fontWeight, !weight.isEmpty {
            lines.append("\(indent)    fontWeight: \"\(escapeJSString(weight))\",")
        }
        if let family = node.fontFamily, !family.isEmpty {
            lines.append("\(indent)    fontFamily: \"\(escapeJSString(family))\",")
        }
        if let align = node.textAlign, !align.isEmpty {
            lines.append("\(indent)    textAlign: \"\(escapeJSString(align))\",")
            if align == "center" {
                lines.append("\(indent)    display: \"flex\",")
                lines.append("\(indent)    alignItems: \"center\",")
                lines.append("\(indent)    justifyContent: \"center\",")
            }
        }
        if let fill = node.fill {
            lines.append("\(indent)    color: \"\(escapeJSString(fill))\",")
        }
        lines.append(contentsOf: reactOpacityAndStrokeStyleLines(node, indent: indent + "    "))
        lines.append("\(indent)  }}")
        lines.append("\(indent)>")
        lines.append("\(indent)  {\(jsStringLiteral(content))}")
        lines.append("\(indent)</div>")
        return lines
    }

    private static func reactOpacityAndStrokeStyleLines(_ node: DesignNode, indent: String) -> [String] {
        var lines: [String] = []
        if let opacity = node.opacity {
            lines.append("\(indent)opacity: \(formatNumber(min(max(opacity, 0), 1))),")
        }
        if let stroke = node.stroke, !stroke.isEmpty {
            let width = node.strokeWidth ?? 1
            lines.append("\(indent)borderStyle: \"solid\",")
            lines.append("\(indent)borderColor: \"\(escapeJSString(stroke))\",")
            lines.append("\(indent)borderWidth: \(formatNumber(max(width, 0))),")
            lines.append("\(indent)boxSizing: \"border-box\",")
        }
        return lines
    }

    private static func reactBackgroundStyle(_ fill: String?, indent: String) -> String {
        guard let fill, !fill.isEmpty else {
            return "\(indent)backgroundColor: \"transparent\","
        }
        if fill.range(of: "gradient(", options: .caseInsensitive) != nil {
            return "\(indent)background: \"\(escapeJSString(fill))\","
        }
        return "\(indent)backgroundColor: \"\(escapeJSString(fill))\","
    }

    private static func reactComponentName(from name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = trimmed.split { !$0.isLetter && !$0.isNumber }
        let parts = words.map { part -> String in
            let s = String(part)
            guard let first = s.first else { return "" }
            return String(first).uppercased() + s.dropFirst()
        }.filter { !$0.isEmpty }
        let base = parts.joined()
        return base.isEmpty ? "GeneratedScreen" : base
    }

    private static func jsStringLiteral(_ value: String) -> String {
        "\"\(value)\""
    }

    private static func escapeJSString(_ value: String) -> String {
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
}
