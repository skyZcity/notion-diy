import Foundation

public enum DesignChangeSetDecoding {
    private enum DiagnosticCode {
        static let truncated = "json.truncated"
        static let invalid = "json.invalid"
        static let unsupported = "input.unsupported"
    }

    // MARK: - Public API

    public static func decodeOutcome(fromArgumentsJSON json: String) -> DesignDecodeOutcome {
        // 1. Trim whitespace
        var sanitized = json.trimmingCharacters(in: .whitespacesAndNewlines)

        // 2. BOM/NUL sanitation
        var hadSanitization = false
        if sanitized.unicodeScalars.first == "\u{FEFF}" {
            sanitized = String(sanitized.unicodeScalars.dropFirst())
            hadSanitization = true
        }
        if sanitized.contains("\u{0000}") {
            sanitized = sanitized.replacingOccurrences(of: "\u{0000}", with: "")
            hadSanitization = true
        }
        sanitized = sanitized.trimmingCharacters(in: .whitespacesAndNewlines)

        var syntaxDiagnostics: [DesignDecodeDiagnostic] = []
        if hadSanitization {
            syntaxDiagnostics.append(DesignDecodeDiagnostic(
                code: "normalize.sanitizedText",
                severity: .info,
                path: "$",
                message: "Removed BOM or NUL characters from input."
            ))
        }

        // 3. Empty rejection
        guard !sanitized.isEmpty else {
            return .rejected(
                source: .unknown,
                diagnostics: [
                    DesignDecodeDiagnostic(
                        code: DiagnosticCode.truncated,
                        severity: .error,
                        path: "$",
                        message: "The JSON input is empty."
                    )
                ]
            )
        }

        // Must start with {
        guard let firstNonWhitespace = sanitized.unicodeScalars.first(where: {
            !CharacterSet.whitespacesAndNewlines.contains($0)
        }), firstNonWhitespace == "{" else {
            return .rejected(
                source: .unknown,
                diagnostics: [
                    DesignDecodeDiagnostic(
                        code: DiagnosticCode.unsupported,
                        severity: .error,
                        path: "$",
                        message: "Input is not a JSON object."
                    )
                ]
            )
        }

        // 4. Terminal-} truncation check — last non-whitespace must be }.
        let lastNonWS = sanitized.unicodeScalars.last(where: {
            !CharacterSet.whitespacesAndNewlines.contains($0)
        })
        guard lastNonWS == "}" else {
            return .rejected(
                source: .unknown,
                diagnostics: syntaxDiagnostics + [
                    DesignDecodeDiagnostic(
                        code: DiagnosticCode.truncated,
                        severity: .error,
                        path: "$",
                        message: "The JSON input is truncated."
                    )
                ]
            )
        }

        // 5. Detect trailing commas outside strings before parsing.
        //    This ensures the normalization path is always exercised when
        //    trailing commas are present, regardless of JSONSerialization leniency.
        var parseTarget = sanitized
        if containsTrailingComma(sanitized) {
            parseTarget = removeTrailingCommas(sanitized)
            syntaxDiagnostics.append(DesignDecodeDiagnostic(
                code: "normalize.trailingComma",
                severity: .info,
                path: "$",
                message: "Removed trailing commas from JSON."
            ))
        }

        // 6. JSON parsing
        guard let data = parseTarget.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // 7. json.invalid — conservatively classify source from top-level keys
            let classifiedSource = classifySourceFromTopLevelKeys(parseTarget)
            return .rejected(
                source: classifiedSource,
                diagnostics: syntaxDiagnostics + [
                    DesignDecodeDiagnostic(
                        code: DiagnosticCode.invalid,
                        severity: .error,
                        path: "$",
                        message: "Input is not valid JSON."
                    )
                ]
            )
        }

        return routeObject(object, syntaxDiagnostics: syntaxDiagnostics)
    }

    /// Throwing compatibility wrapper.
    public static func decode(fromArgumentsJSON json: String) throws -> DesignChangeSet {
        let outcome = decodeOutcome(fromArgumentsJSON: json)
        guard let changeSet = outcome.changeSet else {
            let summary = outcome.diagnostics
                .map { "\($0.path): \($0.message)" }
                .joined(separator: " ")
            throw DesignChangeSetDecodeError.rejected(summary)
        }
        return changeSet
    }

    // MARK: - Routing

    private static func routeObject(
        _ object: [String: Any],
        syntaxDiagnostics: [DesignDecodeDiagnostic]
    ) -> DesignDecodeOutcome {
        if object["document"] != nil {
            return LegacyDesignDocumentDecoder.decode(
                object: object,
                syntaxDiagnostics: syntaxDiagnostics
            )
        }

        if object["version"] != nil && object["root"] != nil && object["nodes"] != nil {
            return decodeDesignIR(object: object, syntaxDiagnostics: syntaxDiagnostics)
        }

        return .rejected(
            source: .unknown,
            diagnostics: syntaxDiagnostics + [
                DesignDecodeDiagnostic(
                    code: DiagnosticCode.unsupported,
                    severity: .error,
                    path: "$",
                    message: "Input does not match Design IR or legacy document format."
                )
            ]
        )
    }

    // MARK: - Design IR path

    private static func decodeDesignIR(
        object: [String: Any],
        syntaxDiagnostics: [DesignDecodeDiagnostic]
    ) -> DesignDecodeOutcome {
        // Try strict schema validation first
        let strictSchemaDiagnostics = DesignIRSchema.validateJSONObject(object)
        let hasSchemaErrors = strictSchemaDiagnostics.contains { $0.severity == .error }
        var strictDecodeDiagnostic: DesignDecodeDiagnostic?

        if !hasSchemaErrors {
            do {
                let data = try JSONSerialization.data(withJSONObject: object)
                let ir = try JSONDecoder().decode(DesignIR.self, from: data)
                return DesignIRCompiler.compile(ir, diagnostics: syntaxDiagnostics)
            } catch {
                strictDecodeDiagnostic = typedDecodeDiagnostic(error)
            }
        }

        // Try normalization
        var normalized = object
        var normalizations: [DesignDecodeDiagnostic] = []
        var normCount = 0
        normalizeIRObject(&normalized, path: "$", diagnostics: &normalizations, count: &normCount)

        let normalizedSchemaDiagnostics = DesignIRSchema.validateJSONObject(normalized)
        let hasNormalizedErrors = normalizedSchemaDiagnostics.contains { $0.severity == .error }
        var normalizedDecodeDiagnostic: DesignDecodeDiagnostic?

        if !hasNormalizedErrors {
            do {
                let data = try JSONSerialization.data(withJSONObject: normalized)
                let ir = try JSONDecoder().decode(DesignIR.self, from: data)
                return DesignIRCompiler.compile(ir, diagnostics: syntaxDiagnostics + normalizations)
            } catch {
                normalizedDecodeDiagnostic = typedDecodeDiagnostic(error)
            }
        }

        let allDiagnostics: [DesignDecodeDiagnostic]
        if let normalizedDecodeDiagnostic {
            allDiagnostics = syntaxDiagnostics + normalizations + [normalizedDecodeDiagnostic]
        } else if let strictDecodeDiagnostic, strictSchemaDiagnostics.isEmpty {
            allDiagnostics = syntaxDiagnostics + [strictDecodeDiagnostic]
        } else {
            allDiagnostics = syntaxDiagnostics + strictSchemaDiagnostics
        }
        return .rejected(
            source: .designIR,
            diagnostics: allDiagnostics.sorted { ($0.path, $0.code) < ($1.path, $1.code) }
        )
    }

    private static func typedDecodeDiagnostic(_ error: Error) -> DesignDecodeDiagnostic {
        let path: String
        let message: String

        switch error {
        case DecodingError.keyNotFound(let key, let context):
            path = jsonPath(context.codingPath + [key])
            message = "Required field could not be decoded."
        case DecodingError.valueNotFound(_, let context):
            path = jsonPath(context.codingPath)
            message = "Required value could not be decoded."
        case DecodingError.typeMismatch(_, let context):
            path = jsonPath(context.codingPath)
            message = "Value has an incompatible type."
        case DecodingError.dataCorrupted(let context):
            path = jsonPath(context.codingPath)
            message = "Value could not be decoded."
        default:
            path = "$"
            message = "Design IR could not be decoded."
        }

        return DesignDecodeDiagnostic(
            code: "schema.decodeFailure",
            severity: .error,
            path: path,
            message: message
        )
    }

    private static func jsonPath(_ codingPath: [CodingKey]) -> String {
        codingPath.reduce(into: "$") { path, key in
            if let index = key.intValue {
                path += "[\(index)]"
            } else {
                path += ".\(key.stringValue)"
            }
        }
    }

    // MARK: - IR Normalization

    private static let irKindAliases: [String: String] = [
        "container": "frame", "group": "frame", "stack": "frame", "screen": "frame",
        "label": "text", "title": "text", "paragraph": "text", "caption": "text",
        "rectangle": "rect", "box": "rect", "button": "rect", "shape": "rect",
        "circle": "rect", "ellipse": "rect", "image": "rect", "icon": "rect"
    ]

    private static let numericFields: Set<String> = [
        "x", "y", "width", "height", "fontSize", "opacity",
        "strokeWidth", "cornerRadius", "transitionMs"
    ]

    private static func normalizeIRObject(
        _ object: inout [String: Any],
        path: String,
        diagnostics: inout [DesignDecodeDiagnostic],
        count: inout Int
    ) {
        // Normalize viewport numeric strings
        if var viewport = object["viewport"] as? [String: Any] {
            normalizeNumericFields(&viewport, path: "\(path).viewport", diagnostics: &diagnostics, count: &count)
            object["viewport"] = viewport
        }

        // Normalize nodes
        if var nodes = object["nodes"] as? [[String: Any]] {
            for i in 0..<nodes.count {
                normalizeIRNode(&nodes[i], path: "\(path).nodes[\(i)]", diagnostics: &diagnostics, count: &count)
            }
            object["nodes"] = nodes
        }

        // Normalize numberTokens[].value
        if var tokens = object["numberTokens"] as? [[String: Any]] {
            for i in 0..<tokens.count {
                if let str = tokens[i]["value"] as? String,
                   let num = Double(str),
                   num.isFinite
                {
                    tokens[i]["value"] = num
                    diagnostics.append(DesignDecodeDiagnostic(
                        code: "normalize.numberString",
                        severity: .info,
                        path: "\(path).numberTokens[\(i)].value",
                        message: "Converted numeric string to number.",
                        before: str,
                        after: String(num)
                    ))
                    count += 1
                }
            }
            object["numberTokens"] = tokens
        }
    }

    private static func normalizeIRNode(
        _ node: inout [String: Any],
        path: String,
        diagnostics: inout [DesignDecodeDiagnostic],
        count: inout Int
    ) {
        // Normalize kind alias
        if let kind = node["kind"] as? String {
            let lowered = kind.lowercased()
            if let canonical = irKindAliases[lowered] {
                node["kind"] = canonical
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "normalize.kindAlias",
                    severity: .info,
                    path: "\(path).kind",
                    message: "Mapped kind alias to \(canonical).",
                    before: kind,
                    after: canonical
                ))
                count += 1
            }
        }

        // Normalize layout numeric strings
        if var layout = node["layout"] as? [String: Any] {
            normalizeNumericFields(&layout, path: "\(path).layout", diagnostics: &diagnostics, count: &count)
            node["layout"] = layout
        }

        // Normalize style numeric strings
        if var style = node["style"] as? [String: Any] {
            normalizeNumericFields(&style, path: "\(path).style", diagnostics: &diagnostics, count: &count)
            node["style"] = style
        }

        // Normalize typography numeric strings
        if var typography = node["typography"] as? [String: Any] {
            normalizeNumericFields(&typography, path: "\(path).typography", diagnostics: &diagnostics, count: &count)
            node["typography"] = typography
        }

        // Normalize responsive overrides (compact/regular for IR, phone/tablet/desktop for legacy)
        if var responsive = node["responsive"] as? [String: Any] {
            for key in responsive.keys.sorted() {
                if var override = responsive[key] as? [String: Any] {
                    let responsiveFields: Set<String> = ["x", "y", "width", "height", "fontSize"]
                    for field in responsiveFields.sorted() {
                        if let str = override[field] as? String,
                           let num = Double(str),
                           num.isFinite
                        {
                            override[field] = num
                            diagnostics.append(DesignDecodeDiagnostic(
                                code: "normalize.numberString",
                                severity: .info,
                                path: "\(path).responsive.\(key).\(field)",
                                message: "Converted numeric string to number.",
                                before: str,
                                after: String(num)
                            ))
                            count += 1
                        }
                    }
                    responsive[key] = override
                }
            }
            node["responsive"] = responsive
        }
    }

    private static func normalizeNumericFields(
        _ object: inout [String: Any],
        path: String,
        diagnostics: inout [DesignDecodeDiagnostic],
        count: inout Int
    ) {
        for field in numericFields.sorted() {
            if let str = object[field] as? String,
               let num = Double(str),
               num.isFinite
            {
                object[field] = num
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "normalize.numberString",
                    severity: .info,
                    path: "\(path).\(field)",
                    message: "Converted numeric string to number.",
                    before: str,
                    after: String(num)
                ))
                count += 1
            }
        }
    }

    // MARK: - Source classification from top-level keys

    /// Conservative lexical classifier that identifies only actual top-level object
    /// keys: a closing key-quote must be followed by optional whitespace then `:`.
    /// String values, nested keys, and keys after the outer object closes are never
    /// treated as top-level keys. Arrays and nesting are tracked so depth never
    /// underflows past the outer object. Escaped characters inside keys are skipped
    /// conservatively — any key containing backslash is ignored entirely.
    private static func classifySourceFromTopLevelKeys(_ json: String) -> DesignInputSource {
        let scalars = Array(json.unicodeScalars)
        var objectDepth = 0      // `{` / `}` nesting
        var arrayDepth = 0       // `[` / `]` nesting
        var inString = false
        var escaped = false
        var topLevelKeys: [String] = []

        var i = 0
        while i < scalars.count {
            let s = scalars[i]

            // Handle escape sequences inside strings
            if escaped {
                escaped = false
                i += 1
                continue
            }
            if inString {
                if s == "\\" { escaped = true; i += 1; continue }
                if s == "\"" {
                    inString = false
                    i += 1
                    continue
                }
                i += 1
                continue
            }

            // Not inside a string
            if s == "\"" {
                // Start of a string — is this a top-level key candidate?
                // Only at objectDepth == 1, arrayDepth == 0, and after `{` or `,`.
                if objectDepth == 1 && arrayDepth == 0 {
                    // Check: the previous non-whitespace must be `{` or `,`
                    var k = i - 1
                    while k >= 0 && CharacterSet.whitespacesAndNewlines.contains(scalars[k]) { k -= 1 }
                    let prevIsStructural = k >= 0 && (scalars[k] == "{" || scalars[k] == ",")

                    if prevIsStructural {
                        // Read the key contents, tracking escapes
                        var j = i + 1
                        var keyChars: [Unicode.Scalar] = []
                        var keyHasEscape = false
                        while j < scalars.count {
                            let c = scalars[j]
                            if c == "\\" {
                                keyHasEscape = true
                                j += 2  // skip the escaped character
                                continue
                            }
                            if c == "\"" { break }
                            keyChars.append(c)
                            j += 1
                        }
                        // j now points at closing quote
                        // Verify: closing quote followed by optional whitespace then `:` only if no escapes
                        if j < scalars.count && !keyHasEscape {
                            var m = j + 1
                            while m < scalars.count && CharacterSet.whitespacesAndNewlines.contains(scalars[m]) { m += 1 }
                            if m < scalars.count && scalars[m] == ":" {
                                let key = String(String.UnicodeScalarView(keyChars))
                                topLevelKeys.append(key)
                            }
                        }
                        // Advance past the closing quote
                        inString = false
                        i = j + 1
                        continue
                    }
                }
                // Not a top-level key — enter string mode
                inString = true
                i += 1
                continue
            }

            // Structural characters
            if s == "{" { objectDepth += 1; i += 1; continue }
            if s == "}" {
                objectDepth -= 1
                if objectDepth == 0 {
                    // Outer object closed — stop scanning
                    break
                }
                // If objectDepth goes negative, the braces are malformed; stop
                if objectDepth < 0 { break }
                i += 1
                continue
            }
            if s == "[" { arrayDepth += 1; i += 1; continue }
            if s == "]" {
                arrayDepth -= 1
                if arrayDepth < 0 { break }  // malformed; stop
                i += 1
                continue
            }

            i += 1
        }

        if topLevelKeys.contains("document") { return .legacyDocument }
        if topLevelKeys.contains("version") && topLevelKeys.contains("root") && topLevelKeys.contains("nodes") {
            return .designIR
        }
        return .unknown
    }

    // MARK: - Trailing comma detection and removal

    /// Returns true if the JSON string contains a comma whose IMMEDIATE next
    /// non-whitespace character is `}` or `]` (outside of string literals).
    private static func containsTrailingComma(_ json: String) -> Bool {
        var inString = false
        var escaped = false
        let scalars = Array(json.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            if escaped {
                escaped = false
                i += 1
                continue
            }
            if s == "\\" {
                if inString { escaped = true }
                i += 1
                continue
            }
            if s == "\"" {
                inString.toggle()
                i += 1
                continue
            }
            if inString {
                i += 1
                continue
            }
            if s == "," {
                var j = i + 1
                while j < scalars.count
                    && CharacterSet.whitespacesAndNewlines.contains(scalars[j]) {
                    j += 1
                }
                if j < scalars.count && (scalars[j] == "}" || scalars[j] == "]") {
                    return true
                }
            }
            i += 1
        }
        return false
    }

    private static func removeTrailingCommas(_ json: String) -> String {
        let scalars = Array(json.unicodeScalars)
        var keep = [Bool](repeating: true, count: scalars.count)
        var inString = false
        var escaped = false
        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            if escaped {
                escaped = false
                i += 1
                continue
            }
            if s == "\\" {
                if inString { escaped = true }
                i += 1
                continue
            }
            if s == "\"" {
                inString.toggle()
                i += 1
                continue
            }
            if inString {
                i += 1
                continue
            }
            if s == "," {
                var j = i + 1
                while j < scalars.count
                    && CharacterSet.whitespacesAndNewlines.contains(scalars[j]) {
                    j += 1
                }
                if j < scalars.count && (scalars[j] == "}" || scalars[j] == "]") {
                    keep[i] = false
                }
            }
            i += 1
        }
        var result = String.UnicodeScalarView()
        result.reserveCapacity(scalars.count)
        for (idx, s) in scalars.enumerated() {
            if keep[idx] { result.append(s) }
        }
        return String(result)
    }

    // MARK: - Formatting helpers (kept for compatibility)

    static func formatDecodingError(_ error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return error.localizedDescription
        }
        switch decodingError {
        case .keyNotFound(let key, let context):
            let path = codingPathDescription(context.codingPath + [key])
            return "Missing field \(path)."
        case .valueNotFound(let type, let context):
            let path = codingPathDescription(context.codingPath)
            return "Missing value for \(path) (expected \(type))."
        case .typeMismatch(let type, let context):
            let path = codingPathDescription(context.codingPath)
            return "Type mismatch at \(path) (expected \(type))."
        case .dataCorrupted(let context):
            let path = codingPathDescription(context.codingPath)
            if path == "(root)" {
                return context.debugDescription
            }
            return "Corrupted data at \(path): \(context.debugDescription)"
        @unknown default:
            return decodingError.localizedDescription
        }
    }

    private static func codingPathDescription(_ path: [CodingKey]) -> String {
        guard !path.isEmpty else { return "(root)" }
        return path.map { key in
            if let intValue = key.intValue {
                return "[\(intValue)]"
            }
            return key.stringValue
        }.joined(separator: ".")
        .replacingOccurrences(of: ".[", with: "[")
    }
}
