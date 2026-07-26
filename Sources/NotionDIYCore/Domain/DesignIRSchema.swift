import Foundation

public enum DesignIRSchema {
    public static let parametersJSONSchema: String = """
    {
      "type": "object",
      "properties": {
        "version": { "type": "integer", "const": 1 },
        "pageID": { "type": "string", "format": "uuid" },
        "name": { "type": "string" },
        "viewport": {
          "type": "object",
          "properties": {
            "width": { "type": "number" },
            "height": { "type": "number" }
          },
          "required": ["width", "height"],
          "additionalProperties": false
        },
        "root": { "type": "string" },
        "nodes": {
          "type": "array",
          "items": {
            "type": "object",
            "properties": {
              "key": { "type": "string" },
              "kind": { "type": "string", "enum": ["frame", "text", "rect", "instance"] },
              "name": { "type": "string" },
              "layout": {
                "type": "object",
                "properties": {
                  "x": { "type": "number" },
                  "y": { "type": "number" },
                  "width": { "type": "number" },
                  "height": { "type": "number" }
                },
                "required": ["x", "y", "width", "height"],
                "additionalProperties": false
              },
              "text": { "type": "string" },
              "typography": {
                "type": "object",
                "properties": {
                  "fontSize": { "type": "number" },
                  "fontWeight": { "type": "string" },
                  "textAlign": { "type": "string" },
                  "fontFamily": { "type": "string" }
                },
                "additionalProperties": false
              },
              "style": {
                "type": "object",
                "properties": {
                  "fill": { "type": "string" },
                  "hoverFill": { "type": "string" },
                  "pressFill": { "type": "string" },
                  "transitionMs": { "type": "number" },
                  "opacity": { "type": "number" },
                  "stroke": { "type": "string" },
                  "strokeWidth": { "type": "number" },
                  "cornerRadius": { "type": "number" }
                },
                "additionalProperties": false
              },
              "interaction": {
                "type": "object",
                "properties": {
                  "linkURL": { "type": "string" },
                  "linkPageID": { "type": "string", "format": "uuid" }
                },
                "additionalProperties": false
              },
              "instance": {
                "type": "object",
                "properties": {
                  "component": { "type": "string" },
                  "variant": { "type": "string" }
                },
                "required": ["component"],
                "additionalProperties": false
              },
              "numberBindings": {
                "type": "object",
                "properties": {
                  "x": { "type": "string" },
                  "y": { "type": "string" },
                  "width": { "type": "string" },
                  "height": { "type": "string" },
                  "fontSize": { "type": "string" },
                  "cornerRadius": { "type": "string" }
                },
                "additionalProperties": false
              },
              "responsive": {
                "type": "object",
                "properties": {
                  "compact": {
                    "type": "object",
                    "properties": {
                      "x": { "type": "number" },
                      "y": { "type": "number" },
                      "width": { "type": "number" },
                      "height": { "type": "number" }
                    },
                    "required": ["x", "y", "width", "height"],
                    "additionalProperties": false
                  },
                  "regular": {
                    "type": "object",
                    "properties": {
                      "x": { "type": "number" },
                      "y": { "type": "number" },
                      "width": { "type": "number" },
                      "height": { "type": "number" }
                    },
                    "required": ["x", "y", "width", "height"],
                    "additionalProperties": false
                  }
                },
                "additionalProperties": false
              },
              "children": { "type": "array", "items": { "type": "string" } }
            },
            "required": ["key", "kind", "layout"],
            "additionalProperties": false
          }
        },
        "colorTokens": {
          "type": "array",
          "items": {
            "type": "object",
            "properties": {
              "key": { "type": "string" },
              "name": { "type": "string" },
              "color": { "type": "string" }
            },
            "required": ["key", "name", "color"],
            "additionalProperties": false
          }
        },
        "numberTokens": {
          "type": "array",
          "items": {
            "type": "object",
            "properties": {
              "key": { "type": "string" },
              "name": { "type": "string" },
              "value": { "type": "number" }
            },
            "required": ["key", "name", "value"],
            "additionalProperties": false
          }
        },
        "components": {
          "type": "array",
          "items": {
            "type": "object",
            "properties": {
              "key": { "type": "string" },
              "name": { "type": "string" },
              "root": { "type": "string" },
              "variants": {
                "type": "array",
                "items": {
                  "type": "object",
                  "properties": {
                    "key": { "type": "string" },
                    "name": { "type": "string" },
                    "root": { "type": "string" }
                  },
                  "required": ["key", "name", "root"],
                  "additionalProperties": false
                }
              }
            },
            "required": ["key", "name", "root"],
            "additionalProperties": false
          }
        }
      },
      "required": ["version", "pageID", "name", "viewport", "root", "nodes"],
      "additionalProperties": false
    }
    """

    private static let allowedNodeKinds: Set<String> = ["frame", "text", "rect", "instance"]

    // MARK: - Key sets

    private static let topLevelKeys: Set<String> = [
        "version", "pageID", "name", "viewport", "root", "nodes",
        "colorTokens", "numberTokens", "components"
    ]
    private static let topLevelRequired: Set<String> = [
        "version", "pageID", "name", "viewport", "root", "nodes"
    ]
    private static let viewportKeys: Set<String> = ["width", "height"]
    private static let viewportRequired: Set<String> = ["width", "height"]
    private static let layoutKeys: Set<String> = ["x", "y", "width", "height"]
    private static let layoutRequired: Set<String> = ["x", "y", "width", "height"]
    private static let nodeKeys: Set<String> = [
        "key", "kind", "name", "layout", "text", "typography", "style",
        "interaction", "instance", "numberBindings", "responsive", "children"
    ]
    private static let nodeRequired: Set<String> = ["key", "kind", "layout"]
    private static let styleKeys: Set<String> = [
        "fill", "hoverFill", "pressFill", "transitionMs", "opacity",
        "stroke", "strokeWidth", "cornerRadius"
    ]
    private static let typographyKeys: Set<String> = [
        "fontSize", "fontWeight", "textAlign", "fontFamily"
    ]
    private static let interactionKeys: Set<String> = ["linkURL", "linkPageID"]
    private static let instanceRefKeys: Set<String> = ["component", "variant"]
    private static let instanceRefRequired: Set<String> = ["component"]
    private static let numberBindingsKeys: Set<String> = [
        "x", "y", "width", "height", "fontSize", "cornerRadius"
    ]
    private static let responsiveKeys: Set<String> = ["compact", "regular"]
    private static let colorTokenKeys: Set<String> = ["key", "name", "color"]
    private static let colorTokenRequired: Set<String> = ["key", "name", "color"]
    private static let numberTokenKeys: Set<String> = ["key", "name", "value"]
    private static let numberTokenRequired: Set<String> = ["key", "name", "value"]
    private static let componentKeys: Set<String> = ["key", "name", "root", "variants"]
    private static let componentRequired: Set<String> = ["key", "name", "root"]
    private static let variantKeys: Set<String> = ["key", "name", "root"]
    private static let variantRequired: Set<String> = ["key", "name", "root"]

    // MARK: - Expected JSON types per field ("string", "number", "bool", "object", "array")

    private static let topLevelTypes: [String: String] = [
        "version": "number", "pageID": "string", "name": "string",
        "viewport": "object", "root": "string", "nodes": "array",
        "colorTokens": "array", "numberTokens": "array", "components": "array"
    ]
    private static let viewportTypes: [String: String] = [
        "width": "number", "height": "number"
    ]
    private static let layoutTypes: [String: String] = [
        "x": "number", "y": "number", "width": "number", "height": "number"
    ]
    private static let nodeTypes: [String: String] = [
        "key": "string", "kind": "string", "name": "string",
        "layout": "object", "text": "string", "typography": "object",
        "style": "object", "interaction": "object", "instance": "object",
        "numberBindings": "object", "responsive": "object", "children": "array"
    ]
    private static let styleTypes: [String: String] = [
        "fill": "string", "hoverFill": "string", "pressFill": "string",
        "transitionMs": "number", "opacity": "number",
        "stroke": "string", "strokeWidth": "number", "cornerRadius": "number"
    ]
    private static let typographyTypes: [String: String] = [
        "fontSize": "number", "fontWeight": "string",
        "textAlign": "string", "fontFamily": "string"
    ]
    private static let interactionTypes: [String: String] = [
        "linkURL": "string", "linkPageID": "string"
    ]
    private static let instanceRefTypes: [String: String] = [
        "component": "string", "variant": "string"
    ]
    private static let numberBindingsTypes: [String: String] = [
        "x": "string", "y": "string", "width": "string",
        "height": "string", "fontSize": "string", "cornerRadius": "string"
    ]
    private static let colorTokenTypes: [String: String] = [
        "key": "string", "name": "string", "color": "string"
    ]
    private static let numberTokenTypes: [String: String] = [
        "key": "string", "name": "string", "value": "number"
    ]
    private static let componentTypes: [String: String] = [
        "key": "string", "name": "string", "root": "string", "variants": "array"
    ]
    private static let variantTypes: [String: String] = [
        "key": "string", "name": "string", "root": "string"
    ]

    // MARK: - Public entry points

    public static func validateJSONObject(_ data: Data) -> [DesignDecodeDiagnostic] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [
                DesignDecodeDiagnostic(
                    code: "json.invalid",
                    severity: .error,
                    path: "$",
                    message: "Input is not valid JSON."
                )
            ]
        }
        return validateTopLevel(object)
    }

    public static func validateJSONObject(_ object: [String: Any]) -> [DesignDecodeDiagnostic] {
        validateTopLevel(object)
    }

    // MARK: - Top-level validation

    private static func validateTopLevel(_ object: [String: Any]) -> [DesignDecodeDiagnostic] {
        var diagnostics: [DesignDecodeDiagnostic] = []

        // Type checks for all present top-level fields
        for (key, expectedType) in topLevelTypes.sorted(by: { $0.key < $1.key }) {
            guard let value = object[key] else { continue }
            if !matchesType(value, expected: expectedType) {
                diagnostics.append(typeMismatch(path: "$.\(key)", expected: expectedType, value: value))
            }
        }

        // Version special check
        if let version = object["version"] as? Int, version != 1 {
            diagnostics.append(DesignDecodeDiagnostic(
                code: "schema.unsupportedVersion",
                severity: .error,
                path: "$.version",
                message: "Unsupported version \(version); expected 1."
            ))
        }

        // Required fields
        for field in topLevelRequired.sorted() {
            if object[field] == nil {
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "schema.missingField",
                    severity: .error,
                    path: "$.\(field)",
                    message: "Missing required field '\(field)'."
                ))
            }
        }

        // Unknown fields
        for key in object.keys.sorted() where !topLevelKeys.contains(key) {
            diagnostics.append(DesignDecodeDiagnostic(
                code: "schema.unknownField",
                severity: .error,
                path: "$.\(key)",
                message: "Unknown field '\(key)'."
            ))
        }

        // Viewport
        if let viewport = object["viewport"] as? [String: Any] {
            diagnostics.append(contentsOf: validateTypedObject(
                viewport, path: "$.viewport",
                allowedKeys: viewportKeys, requiredKeys: viewportRequired,
                typeMap: viewportTypes
            ))
        }

        // Nodes array
        if let nodes = object["nodes"] as? [[String: Any]] {
            for (index, node) in nodes.enumerated() {
                diagnostics.append(contentsOf: validateNode(node, at: index))
            }
        }

        // Color tokens
        if let tokens = object["colorTokens"] as? [[String: Any]] {
            for (index, token) in tokens.enumerated() {
                diagnostics.append(contentsOf: validateTypedObject(
                    token, path: "$.colorTokens[\(index)]",
                    allowedKeys: colorTokenKeys, requiredKeys: colorTokenRequired,
                    typeMap: colorTokenTypes
                ))
            }
        }

        // Number tokens
        if let tokens = object["numberTokens"] as? [[String: Any]] {
            for (index, token) in tokens.enumerated() {
                diagnostics.append(contentsOf: validateTypedObject(
                    token, path: "$.numberTokens[\(index)]",
                    allowedKeys: numberTokenKeys, requiredKeys: numberTokenRequired,
                    typeMap: numberTokenTypes
                ))
            }
        }

        // Components
        if let components = object["components"] as? [[String: Any]] {
            for (index, component) in components.enumerated() {
                diagnostics.append(contentsOf: validateComponent(component, at: index))
            }
        }

        // Sort by path for deterministic ordering
        diagnostics.sort { $0.path < $1.path }
        return diagnostics
    }

    // MARK: - Node validation

    private static func validateNode(_ node: [String: Any], at index: Int) -> [DesignDecodeDiagnostic] {
        let path = "$.nodes[\(index)]"
        var diagnostics: [DesignDecodeDiagnostic] = []

        // Type checks for all present node fields
        for (key, expectedType) in nodeTypes.sorted(by: { $0.key < $1.key }) {
            guard let value = node[key] else { continue }
            if !matchesType(value, expected: expectedType) {
                diagnostics.append(typeMismatch(path: "\(path).\(key)", expected: expectedType, value: value))
            }
        }

        // Kind validation (only if it's actually a string)
        if let kind = node["kind"] as? String, !allowedNodeKinds.contains(kind) {
            diagnostics.append(DesignDecodeDiagnostic(
                code: "schema.unknownKind",
                severity: .error,
                path: "\(path).kind",
                message: "Unknown node kind '\(kind)'."
            ))
        }

        // Required fields
        for field in nodeRequired.sorted() {
            if node[field] == nil {
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "schema.missingField",
                    severity: .error,
                    path: "\(path).\(field)",
                    message: "Missing required field '\(field)'."
                ))
            }
        }

        // Unknown fields
        for key in node.keys.sorted() where !nodeKeys.contains(key) {
            diagnostics.append(DesignDecodeDiagnostic(
                code: "schema.unknownField",
                severity: .error,
                path: "\(path).\(key)",
                message: "Unknown field '\(key)'."
            ))
        }

        // Layout
        if let layout = node["layout"] as? [String: Any] {
            diagnostics.append(contentsOf: validateTypedObject(
                layout, path: "\(path).layout",
                allowedKeys: layoutKeys, requiredKeys: layoutRequired,
                typeMap: layoutTypes
            ))
        }

        // Style
        if let style = node["style"] as? [String: Any] {
            diagnostics.append(contentsOf: validateTypedObject(
                style, path: "\(path).style",
                allowedKeys: styleKeys, requiredKeys: [],
                typeMap: styleTypes
            ))
        }

        // Typography
        if let typography = node["typography"] as? [String: Any] {
            diagnostics.append(contentsOf: validateTypedObject(
                typography, path: "\(path).typography",
                allowedKeys: typographyKeys, requiredKeys: [],
                typeMap: typographyTypes
            ))
        }

        // Interaction
        if let interaction = node["interaction"] as? [String: Any] {
            diagnostics.append(contentsOf: validateTypedObject(
                interaction, path: "\(path).interaction",
                allowedKeys: interactionKeys, requiredKeys: [],
                typeMap: interactionTypes
            ))
        }

        // Instance
        if let instance = node["instance"] as? [String: Any] {
            diagnostics.append(contentsOf: validateTypedObject(
                instance, path: "\(path).instance",
                allowedKeys: instanceRefKeys, requiredKeys: instanceRefRequired,
                typeMap: instanceRefTypes
            ))
        }

        // Number bindings
        if let bindings = node["numberBindings"] as? [String: Any] {
            diagnostics.append(contentsOf: validateTypedObject(
                bindings, path: "\(path).numberBindings",
                allowedKeys: numberBindingsKeys, requiredKeys: [],
                typeMap: numberBindingsTypes
            ))
        }

        // Responsive
        if let responsive = node["responsive"] as? [String: Any] {
            for key in responsive.keys.sorted() where !responsiveKeys.contains(key) {
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "schema.unknownField",
                    severity: .error,
                    path: "\(path).responsive.\(key)",
                    message: "Unknown field '\(key)'."
                ))
            }
            if let compact = responsive["compact"] as? [String: Any] {
                diagnostics.append(contentsOf: validateTypedObject(
                    compact, path: "\(path).responsive.compact",
                    allowedKeys: layoutKeys, requiredKeys: layoutRequired,
                    typeMap: layoutTypes
                ))
            }
            if let regular = responsive["regular"] as? [String: Any] {
                diagnostics.append(contentsOf: validateTypedObject(
                    regular, path: "\(path).responsive.regular",
                    allowedKeys: layoutKeys, requiredKeys: layoutRequired,
                    typeMap: layoutTypes
                ))
            }
        }

        return diagnostics
    }

    // MARK: - Component validation

    private static func validateComponent(_ component: [String: Any], at index: Int) -> [DesignDecodeDiagnostic] {
        let path = "$.components[\(index)]"
        var diagnostics: [DesignDecodeDiagnostic] = []

        // Type checks
        for (key, expectedType) in componentTypes.sorted(by: { $0.key < $1.key }) {
            guard let value = component[key] else { continue }
            if !matchesType(value, expected: expectedType) {
                diagnostics.append(typeMismatch(path: "\(path).\(key)", expected: expectedType, value: value))
            }
        }

        for field in componentRequired.sorted() {
            if component[field] == nil {
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "schema.missingField",
                    severity: .error,
                    path: "\(path).\(field)",
                    message: "Missing required field '\(field)'."
                ))
            }
        }

        for key in component.keys.sorted() where !componentKeys.contains(key) {
            diagnostics.append(DesignDecodeDiagnostic(
                code: "schema.unknownField",
                severity: .error,
                path: "\(path).\(key)",
                message: "Unknown field '\(key)'."
            ))
        }

        if let variants = component["variants"] as? [[String: Any]] {
            for (vIndex, variant) in variants.enumerated() {
                let vPath = "\(path).variants[\(vIndex)]"

                for (key, expectedType) in variantTypes.sorted(by: { $0.key < $1.key }) {
                    guard let value = variant[key] else { continue }
                    if !matchesType(value, expected: expectedType) {
                        diagnostics.append(typeMismatch(path: "\(vPath).\(key)", expected: expectedType, value: value))
                    }
                }

                for field in variantRequired.sorted() {
                    if variant[field] == nil {
                        diagnostics.append(DesignDecodeDiagnostic(
                            code: "schema.missingField",
                            severity: .error,
                            path: "\(vPath).\(field)",
                            message: "Missing required field '\(field)'."
                        ))
                    }
                }
                for key in variant.keys.sorted() where !variantKeys.contains(key) {
                    diagnostics.append(DesignDecodeDiagnostic(
                        code: "schema.unknownField",
                        severity: .error,
                        path: "\(vPath).\(key)",
                        message: "Unknown field '\(key)'."
                    ))
                }
            }
        }

        return diagnostics
    }

    // MARK: - Generic typed-object validation

    private static func validateTypedObject(
        _ object: [String: Any],
        path: String,
        allowedKeys: Set<String>,
        requiredKeys: Set<String>,
        typeMap: [String: String]
    ) -> [DesignDecodeDiagnostic] {
        var diagnostics: [DesignDecodeDiagnostic] = []

        // Type checks for all present fields
        for (key, expectedType) in typeMap.sorted(by: { $0.key < $1.key }) {
            guard let value = object[key] else { continue }
            if !matchesType(value, expected: expectedType) {
                diagnostics.append(typeMismatch(path: "\(path).\(key)", expected: expectedType, value: value))
            }
        }

        for field in requiredKeys.sorted() {
            if object[field] == nil {
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "schema.missingField",
                    severity: .error,
                    path: "\(path).\(field)",
                    message: "Missing required field '\(field)'."
                ))
            }
        }

        for key in object.keys.sorted() where !allowedKeys.contains(key) {
            diagnostics.append(DesignDecodeDiagnostic(
                code: "schema.unknownField",
                severity: .error,
                path: "\(path).\(key)",
                message: "Unknown field '\(key)'."
            ))
        }

        return diagnostics
    }

    // MARK: - Type helpers

    /// JSONSerialization creates `__NSCFBoolean` for true/false and `__NSCFNumber`
    /// for numeric values. Swift's `is Bool` is unreliable because `Bool` bridges
    /// to `NSNumber`, so we check the ObjC class name to distinguish them.
    private static func isJSONBool(_ value: Any) -> Bool {
        let cls: AnyClass = object_getClass(value as AnyObject) ?? NSObject.self
        return NSStringFromClass(cls) == "__NSCFBoolean"
    }

    private static func matchesType(_ value: Any, expected: String) -> Bool {
        switch expected {
        case "string":
            return value is String
        case "number":
            return value is NSNumber && !isJSONBool(value)
        case "bool":
            return isJSONBool(value)
        case "object":
            return value is [String: Any]
        case "array":
            return value is [Any]
        default:
            return true
        }
    }

    private static func typeMismatch(path: String, expected: String, value: Any) -> DesignDecodeDiagnostic {
        let actual = jsonTypeName(value)
        return DesignDecodeDiagnostic(
            code: "schema.typeMismatch",
            severity: .error,
            path: path,
            message: "Expected \(expected) but got \(actual)."
        )
    }

    private static func jsonTypeName(_ value: Any) -> String {
        if value is String { return "string" }
        if isJSONBool(value) { return "bool" }
        if value is NSNumber { return "number" }
        if value is [String: Any] { return "object" }
        if value is [Any] { return "array" }
        if value is NSNull { return "null" }
        return "unknown"
    }
}
