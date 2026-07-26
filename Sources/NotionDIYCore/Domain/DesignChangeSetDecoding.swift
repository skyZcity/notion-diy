import Foundation

public enum DesignChangeSetDecoding {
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
