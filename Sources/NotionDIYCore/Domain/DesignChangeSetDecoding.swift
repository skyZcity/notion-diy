import Foundation

public enum DesignChangeSetDecoding {
    private enum DiagnosticCode {
        static let truncated = "json.truncated"
        static let invalid = "json.invalid"
        static let unsupported = "input.unsupported"
    }

    public static func decodeOutcome(fromArgumentsJSON json: String) -> DesignDecodeOutcome {
        let sanitized = sanitizeJSONInput(json)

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

        let balanced = isBalancedJSONObject(sanitized)
        if !balanced {
            return .rejected(
                source: .unknown,
                diagnostics: [
                    DesignDecodeDiagnostic(
                        code: DiagnosticCode.truncated,
                        severity: .error,
                        path: "$",
                        message: "The JSON input is truncated."
                    )
                ]
            )
        }

        guard let data = sanitized.data(using: .utf8) else {
            return .rejected(
                source: .unknown,
                diagnostics: [
                    DesignDecodeDiagnostic(
                        code: DiagnosticCode.invalid,
                        severity: .error,
                        path: "$",
                        message: "Input could not be encoded as UTF-8."
                    )
                ]
            )
        }

        guard (try? JSONSerialization.jsonObject(with: data)) != nil else {
            return .rejected(
                source: .unknown,
                diagnostics: [
                    DesignDecodeDiagnostic(
                        code: DiagnosticCode.invalid,
                        severity: .error,
                        path: "$",
                        message: "Input is not valid JSON."
                    )
                ]
            )
        }

        return DesignDecodeOutcome(
            source: .unknown,
            disposition: .strict,
            changeSet: nil,
            diagnostics: [],
            metrics: DesignDecodeMetrics(
                nodeCount: 0,
                normalizationCount: 0,
                recoveryCount: 0,
                errorCount: 0
            )
        )
    }

    private static func sanitizeJSONInput(_ json: String) -> String {
        var result = json
        // Strip BOM
        if result.unicodeScalars.first == "\u{FEFF}" {
            result = String(result.unicodeScalars.dropFirst())
        }
        // Strip NUL characters
        result = result.replacingOccurrences(of: "\u{0000}", with: "")
        // Strip outer whitespace
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    private static func isBalancedJSONObject(_ json: String) -> Bool {
        var depth = 0
        var inString = false
        var escaped = false

        for scalar in json.unicodeScalars {
            if escaped {
                escaped = false
                continue
            }
            if scalar == "\\" {
                if inString {
                    escaped = true
                }
                continue
            }
            if scalar == "\"" {
                inString.toggle()
                continue
            }
            if inString {
                continue
            }
            if scalar == "{" {
                depth += 1
            } else if scalar == "}" {
                depth -= 1
                if depth == 0 {
                    return true
                }
            }
        }
        return false
    }

    public static func decode(fromArgumentsJSON json: String) throws -> DesignChangeSet {
        guard json.data(using: .utf8) != nil else {
            throw DesignChangeSetDecodeError.invalidArgumentsUTF8
        }

        guard let parseResult = AIToolArgumentsJSONRepair.parse(json) else {
            AIToolArgumentsJSONRepair.dumpFailedArguments(json, label: "design")
            throw DesignChangeSetDecodeError.invalidJSONObject(
                AIToolArgumentsJSONRepair.failureHint(json)
            )
        }
        if parseResult.disposition == .recovered {
            let repairs = parseResult.appliedRepairs
                .map(\.rawValue)
                .joined(separator: ",")
            AIExchangeConsoleLog.logToolDecodeFailure(
                toolName: "propose_design_document",
                detail: "recovered: \(repairs)"
            )
        }

        guard let repaired = AIJSONUUIDRepair.repair(parseResult.object) as? [String: Any] else {
            AIToolArgumentsJSONRepair.dumpFailedArguments(json, label: "design")
            throw DesignChangeSetDecodeError.invalidJSONObject(
                AIToolArgumentsJSONRepair.failureHint(json)
            )
        }

        if repaired["document"] is String {
            AIToolArgumentsJSONRepair.dumpFailedArguments(json, label: "design")
            throw DesignChangeSetDecodeError.documentStillStringAfterRepair
        }

        guard let repairedData = try? JSONSerialization.data(withJSONObject: repaired) else {
            AIToolArgumentsJSONRepair.dumpFailedArguments(json, label: "design")
            throw DesignChangeSetDecodeError.invalidJSONObject(
                AIToolArgumentsJSONRepair.failureHint(json)
            )
        }

        do {
            return try JSONDecoder().decode(DesignChangeSet.self, from: repairedData)
        } catch {
            AIToolArgumentsJSONRepair.dumpFailedArguments(json, label: "design")
            throw DesignChangeSetDecodeError.decoding(formatDecodingError(error))
        }
    }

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
