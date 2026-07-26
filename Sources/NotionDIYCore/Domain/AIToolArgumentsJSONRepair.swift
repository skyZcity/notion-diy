import Foundation

/// Parses and repairs streamed AI tool `arguments` JSON before strict decoding.
public enum AIToolArgumentsJSONRepair {
    public static func parseObject(_ json: String) -> [String: Any]? {
        let candidates = candidateStrings(from: json)
        for candidate in candidates {
            for repaired in repairVariants(of: candidate) {
                if let object = parseJSONObject(repaired) {
                    return object
                }
            }
        }
        return nil
    }

    public static func failureHint(_ json: String) -> String {
        let trimmed = sanitize(json)
        if trimmed.isEmpty {
            return "Tool arguments were empty."
        }
        let tail = String(trimmed.suffix(120))
        if !trimmed.hasSuffix("}") && !trimmed.hasSuffix("]") {
            return "Tool arguments look truncated (\(trimmed.utf8.count) bytes). Tail: …\(tail)"
        }
        if let data = trimmed.data(using: .utf8) {
            do {
                _ = try JSONSerialization.jsonObject(with: data)
            } catch {
                return "Tool arguments were not valid JSON (\(trimmed.utf8.count) bytes): \(error.localizedDescription). Tail: …\(tail)"
            }
        }
        return "Tool arguments were not valid JSON (\(trimmed.utf8.count) bytes). Tail: …\(tail)"
    }

    /// Writes failing tool-argument payloads for local debugging (`NOTIONDIY_DUMP_TOOL_ARGS=1` or always under `.tmp` when available).
    public static func dumpFailedArguments(_ json: String, label: String = "design") {
        let trimmed = sanitize(json)
        guard !trimmed.isEmpty else { return }
        let env = ProcessInfo.processInfo.environment
        let shouldDump = env["NOTIONDIY_DUMP_TOOL_ARGS"] != "0"
        guard shouldDump else { return }

        let directory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".tmp", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stamp = Int(Date().timeIntervalSince1970)
        let fileURL = directory.appendingPathComponent("failed-\(label)-tool-args-\(stamp).json")
        try? trimmed.write(to: fileURL, atomically: true, encoding: .utf8)
        let latestURL = directory.appendingPathComponent("failed-\(label)-tool-args-latest.json")
        try? trimmed.write(to: latestURL, atomically: true, encoding: .utf8)
        #if DEBUG
        if AIExchangeConsoleLog.isEnabled() {
            AIExchangeConsoleLog.logToolDecodeFailure(
                toolName: "json_dump",
                detail: "wrote \(trimmed.utf8.count) bytes to \(latestURL.path)"
            )
        }
        #endif
    }

    private static func repairVariants(of json: String) -> [String] {
        var variants: [String] = []
        func append(_ value: String?) {
            guard let value, !variants.contains(value) else { return }
            variants.append(value)
        }

        append(json)
        append(repairDetachedFrameWrapper(json))
        append(repairUnclosedArraysBeforeDocumentKeys(json))
        append(repairOrphanPropertiesAfterObjectClose(json))
        append(repairBalancedJSONPrefix(json))
        append(repairTruncatedJSON(json))
        append(stripTrailingCommas(json))
        for base in variants {
            append(repairDetachedFrameWrapper(base))
            append(repairUnclosedArraysBeforeDocumentKeys(base))
            append(repairOrphanPropertiesAfterObjectClose(base))
            append(repairBalancedJSONPrefix(base))
            append(repairTruncatedJSON(base))
            append(stripTrailingCommas(base))
            if let truncated = repairTruncatedJSON(base) {
                append(stripTrailingCommas(truncated))
                append(repairDetachedFrameWrapper(truncated))
                append(repairUnclosedArraysBeforeDocumentKeys(truncated))
                append(repairOrphanPropertiesAfterObjectClose(truncated))
            }
            if let detached = repairDetachedFrameWrapper(base) {
                append(stripTrailingCommas(detached))
                append(repairTruncatedJSON(detached))
                append(repairUnclosedArraysBeforeDocumentKeys(detached))
                append(repairOrphanPropertiesAfterObjectClose(detached))
            }
            if let closed = repairUnclosedArraysBeforeDocumentKeys(base) {
                append(stripTrailingCommas(closed))
                append(repairDetachedFrameWrapper(closed))
                append(repairTruncatedJSON(closed))
                append(repairOrphanPropertiesAfterObjectClose(closed))
            }
            if let orphan = repairOrphanPropertiesAfterObjectClose(base) {
                append(stripTrailingCommas(orphan))
                append(repairTruncatedJSON(orphan))
                append(repairBalancedJSONPrefix(orphan))
            }
            if let balanced = repairBalancedJSONPrefix(base) {
                append(stripTrailingCommas(balanced))
                append(repairOrphanPropertiesAfterObjectClose(balanced))
            }
        }
        return variants
    }

    private static func parseJSONObject(_ json: String) -> [String: Any]? {
        guard let data = json.data(using: .utf8) else { return nil }
        guard let value = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let object = value as? [String: Any] {
            return object
        }
        if let string = value as? String,
           let nested = parseObject(string) {
            return nested
        }
        return nil
    }

    private static func candidateStrings(from json: String) -> [String] {
        let trimmed = sanitize(json)
        guard !trimmed.isEmpty else { return [] }
        var candidates = [trimmed]
        if let start = trimmed.firstIndex(of: "{"),
           let end = trimmed.lastIndex(of: "}"),
           start < end {
            let slice = String(trimmed[start ... end])
            if slice != trimmed {
                candidates.append(slice)
            }
        }
        return candidates
    }

    private static func sanitize(_ json: String) -> String {
        json
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{feff}", with: "")
            .replacingOccurrences(of: "\u{0000}", with: "")
    }

    private static func stripTrailingCommas(_ json: String) -> String? {
        let pattern = #",(\s*[}\]])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(json.startIndex ..< json.endIndex, in: json)
        let replaced = regex.stringByReplacingMatches(
            in: json,
            range: range,
            withTemplate: "$1"
        )
        return replaced == json ? nil : replaced
    }

    /// Fixes model output where frame metadata appears after `],` without a wrapping object:
    /// `[{card1},{card2}],"height":12,"name":"Container","type":"frame",...},`
    /// -> `[{"children":[{card1},{card2}],"height":12,"name":"Container","type":"frame",...},`
    ///
    /// Key order is not assumed (`type` may appear before `height`, etc.).
    static func repairDetachedFrameWrapper(_ json: String) -> String? {
        guard parseJSONObject(json) == nil else { return nil }

        var current = json
        var changed = false
        for _ in 0 ..< 8 {
            guard let next = repairOneDetachedFrameWrapper(current) else { break }
            if next == current { break }
            current = next
            changed = true
            if parseJSONObject(current) != nil {
                return current
            }
        }
        return changed ? current : nil
    }

    private static func repairOneDetachedFrameWrapper(_ json: String) -> String? {
        let brackets = findDetachedFrameBracketIndices(in: json)
        guard !brackets.isEmpty else { return nil }

        for bracketIndex in brackets.reversed() {
            guard json[bracketIndex] == "]" else { continue }
            guard let wrapStart = findOrphanGroupStart(in: json, before: bracketIndex) else { continue }

            var repaired = json
            repaired.insert(contentsOf: "{\"children\":[", at: wrapStart)
            if repaired != json {
                return repaired
            }
        }
        return nil
    }

    /// Indices of `]` that are followed by object properties including `"type":"frame"`.
    private static func findDetachedFrameBracketIndices(in json: String) -> [String.Index] {
        var indices: [String.Index] = []
        var index = json.startIndex
        var inString = false
        var escaped = false

        while index < json.endIndex {
            let character = json[index]
            if inString {
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                index = json.index(after: index)
                continue
            }

            if character == "\"" {
                inString = true
                index = json.index(after: index)
                continue
            }

            if character == "]" {
                let after = json.index(after: index)
                if metadataAfterArrayCloseIncludesFrameType(in: json, from: after) {
                    indices.append(index)
                }
            }
            index = json.index(after: index)
        }
        return indices
    }

    /// After a `]`, detect `, "…": …, "type":"frame" … }` (any key order; no new `{`/`[` until the object ends).
    private static func metadataAfterArrayCloseIncludesFrameType(
        in json: String,
        from start: String.Index
    ) -> Bool {
        var index = start
        while index < json.endIndex, json[index].isWhitespace {
            index = json.index(after: index)
        }
        guard index < json.endIndex, json[index] == "," else { return false }
        index = json.index(after: index)

        var inString = false
        var escaped = false
        var sawFrameType = false
        var depth = 0

        while index < json.endIndex {
            let character = json[index]
            if inString {
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                index = json.index(after: index)
                continue
            }

            switch character {
            case "\"":
                if let keyRange = stringLiteralRange(in: json, startingAt: index) {
                    let keyText = String(
                        json[json.index(after: keyRange.lowerBound) ..< json.index(before: keyRange.upperBound)]
                    )
                    var cursor = keyRange.upperBound
                    while cursor < json.endIndex, json[cursor].isWhitespace {
                        cursor = json.index(after: cursor)
                    }
                    if cursor < json.endIndex, json[cursor] == ":" {
                        cursor = json.index(after: cursor)
                        while cursor < json.endIndex, json[cursor].isWhitespace {
                            cursor = json.index(after: cursor)
                        }
                        if keyText == "type",
                           cursor < json.endIndex,
                           let valueRange = stringLiteralRange(in: json, startingAt: cursor) {
                            let value = String(
                                json[json.index(after: valueRange.lowerBound) ..< json.index(before: valueRange.upperBound)]
                            )
                            if value == "frame" {
                                sawFrameType = true
                            }
                            index = valueRange.upperBound
                            continue
                        }
                    }
                    index = keyRange.upperBound
                    continue
                }
                inString = true
            case "{", "[":
                depth += 1
            case "}":
                if depth == 0 {
                    return sawFrameType
                }
                depth -= 1
            case "]":
                if depth == 0 {
                    return false
                }
                depth -= 1
            default:
                break
            }
            index = json.index(after: index)
        }
        return false
    }

    private static func stringLiteralRange(
        in json: String,
        startingAt start: String.Index
    ) -> Range<String.Index>? {
        guard start < json.endIndex, json[start] == "\"" else { return nil }
        var index = json.index(after: start)
        var escaped = false
        while index < json.endIndex {
            let character = json[index]
            if escaped {
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "\"" {
                return start ..< json.index(after: index)
            }
            index = json.index(after: index)
        }
        return nil
    }

    private static func findOrphanGroupStart(in json: String, before bracket: String.Index) -> String.Index? {
        let priorBrackets = findDetachedFrameBracketIndices(in: json).filter { $0 < bracket }

        if let lastBracket = priorBrackets.last,
           let frameEnd = endOfFrameObjectMetadata(in: json, arrayCloseAt: lastBracket),
           frameEnd < bracket {
            var start = frameEnd
            while start < bracket {
                let character = json[start]
                if character.isWhitespace || character == "," {
                    start = json.index(after: start)
                    continue
                }
                break
            }
            if start < bracket, json[start] == "{" {
                return start
            }
        }

        return findOrphanGroupStartAfterFirstChild(in: json, before: bracket)
    }

    private static func endOfFrameObjectMetadata(
        in json: String,
        arrayCloseAt bracket: String.Index
    ) -> String.Index? {
        var index = json.index(after: bracket)
        while index < json.endIndex, json[index].isWhitespace {
            index = json.index(after: index)
        }
        guard index < json.endIndex, json[index] == "," else { return nil }
        index = json.index(after: index)

        var inString = false
        var escaped = false
        var depth = 0

        while index < json.endIndex {
            let character = json[index]
            if inString {
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                index = json.index(after: index)
                continue
            }

            switch character {
            case "\"":
                inString = true
            case "{", "[":
                depth += 1
            case "}":
                if depth == 0 {
                    return json.index(after: index)
                }
                depth -= 1
            case "]":
                if depth == 0 {
                    return nil
                }
                depth -= 1
            default:
                break
            }
            index = json.index(after: index)
        }
        return nil
    }

    private static func findOrphanGroupStartAfterFirstChild(
        in json: String,
        before bracket: String.Index
    ) -> String.Index? {
        guard let childrenRange = json.range(of: "\"children\":[", range: json.startIndex ..< bracket) else {
            return nil
        }
        let index = childrenRange.upperBound
        guard index < bracket, json[index] == "{" else { return nil }
        guard let firstObject = forwardJSONObjectRange(in: json, startingAt: index), firstObject.upperBound < bracket else {
            return nil
        }
        var start = firstObject.upperBound
        while start < bracket {
            let character = json[start]
            if character.isWhitespace || character == "," {
                start = json.index(after: start)
                continue
            }
            break
        }
        guard start < bracket, json[start] == "{" else { return nil }
        return start
    }

    private static func forwardJSONObjectRange(
        in json: String,
        startingAt start: String.Index
    ) -> Range<String.Index>? {
        guard json[start] == "{" else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var index = start

        while index < json.endIndex {
            let character = json[index]
            if inString {
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                index = json.index(after: index)
                continue
            }

            switch character {
            case "\"":
                inString = true
            case "{":
                depth += 1
            case "}":
                depth -= 1
                if depth == 0 {
                    return start ..< json.index(after: index)
                }
            default:
                break
            }
            index = json.index(after: index)
        }
        return nil
    }

    /// Closes any open string and bracket/brace runs for truncated streamed JSON.
    static func repairTruncatedJSON(_ json: String) -> String? {
        let trimmed = sanitize(json)
        guard trimmed.contains("{") || trimmed.contains("[") else { return nil }
        let closed = autoCloseBrackets(trimmed)
        return closed == trimmed ? nil : closed
    }

    /// Removes orphan `, "key": value` (and an optional extra `}`) that models insert
    /// after an object closes, e.g. `..."y":0},"y":0}]` → `..."y":0}]`.
    static func repairOrphanPropertiesAfterObjectClose(_ json: String) -> String? {
        guard parseJSONObject(json) == nil else { return nil }
        // Keep the object-closing `}`; only strip the dangling `, "key": value` (+ optional extra `}`).
        let pattern =
            #"(?<=\})\s*,\s*"(?:\\.|[^"\\])*"\s*:\s*(?:null|true|false|-?\d+(?:\.\d+)?|"(?:\\.|[^"\\])*")\s*\}?(?=\s*[}\]])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }

        var current = json
        var changed = false
        for _ in 0 ..< 16 {
            let range = NSRange(current.startIndex ..< current.endIndex, in: current)
            let replaced = regex.stringByReplacingMatches(
                in: current,
                range: range,
                withTemplate: ""
            )
            if replaced == current { break }
            current = replaced
            changed = true
            if parseJSONObject(current) != nil {
                return current
            }
        }
        guard changed else { return nil }
        if let closed = repairTruncatedJSON(current), parseJSONObject(closed) != nil {
            return closed
        }
        if let balanced = repairBalancedJSONPrefix(current) {
            return balanced
        }
        return parseJSONObject(current) != nil ? current : nil
    }

    /// Finds the longest prefix that becomes valid JSON after auto-closing brackets.
    /// Handles trailing garbage / over-closed suffixes from model output.
    static func repairBalancedJSONPrefix(_ json: String) -> String? {
        guard parseJSONObject(json) == nil else { return nil }
        let trimmed = sanitize(json)
        guard trimmed.count >= 16 else { return nil }

        let characters = Array(trimmed)
        let scanFrom = max(0, characters.count - 512)

        // Prefer cut points after closes / string ends / numbers.
        for end in stride(from: characters.count, through: scanFrom + 1, by: -1) {
            let ch = characters[end - 1]
            switch ch {
            case "}", "]", "\"",
                 "0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
                 "e", "l": // ends of true/false/null
                break
            default:
                continue
            }
            let prefix = String(characters[..<end])
            let closed = autoCloseBrackets(prefix)
            if parseJSONObject(closed) != nil {
                return closed
            }
        }

        for end in stride(from: characters.count, through: scanFrom + 1, by: -1) {
            let prefix = String(characters[..<end])
            let closed = autoCloseBrackets(prefix)
            if parseJSONObject(closed) != nil {
                return closed
            }
        }
        return nil
    }

    private static func autoCloseBrackets(_ json: String) -> String {
        var result = ""
        var stack: [Character] = []
        var inString = false
        var escaped = false

        for char in json {
            result.append(char)
            if inString {
                if escaped {
                    escaped = false
                    continue
                }
                if char == "\\" {
                    escaped = true
                    continue
                }
                if char == "\"" {
                    inString = false
                }
                continue
            }

            switch char {
            case "\"":
                inString = true
            case "{", "[":
                stack.append(char)
            case "}":
                if stack.last == "{" { stack.removeLast() }
            case "]":
                if stack.last == "[" { stack.removeLast() }
            default:
                break
            }
        }

        if inString {
            result.append("\"")
        }
        while let open = stack.popLast() {
            result.append(open == "{" ? "}" : "]")
        }
        return result
    }

    /// Closes dangling `root.children` arrays before sibling document keys like `"schemaVersion"` / `"tokens"`.
    static func repairUnclosedArraysBeforeDocumentKeys(_ json: String) -> String? {
        guard parseJSONObject(json) == nil else { return nil }
        let markers = ["\"schemaVersion\"", "\"tokens\"", "\"numberTokens\"", "\"components\""]
        var best: String?
        for marker in markers {
            guard let range = json.range(of: marker) else { continue }
            var insertAt = range.lowerBound
            while insertAt > json.startIndex {
                let previous = json.index(before: insertAt)
                if json[previous].isWhitespace {
                    insertAt = previous
                    continue
                }
                break
            }
            guard insertAt > json.startIndex else { continue }
            let before = json.index(before: insertAt)
            // Expect `},"schemaVersion"` or `} ,"schemaVersion"` — insert `]` before the comma.
            let commaIndex = before
            if json[commaIndex] == "," {
                // ok
            } else if json[commaIndex] == "}" {
                // already object-closed; still may need ] after }
                var repaired = json
                repaired.insert("]", at: insertAt)
                if parseJSONObject(repaired) != nil {
                    best = repaired
                }
                continue
            } else {
                continue
            }

            var repaired = json
            repaired.insert("]", at: commaIndex)
            if parseJSONObject(repaired) != nil {
                return repaired
            }
            // Also try after the preceding `}`
            if commaIndex > json.startIndex {
                let maybeBrace = json.index(before: commaIndex)
                if json[maybeBrace] == "}" {
                    var alt = json
                    alt.insert("]", at: json.index(after: maybeBrace))
                    if parseJSONObject(alt) != nil {
                        return alt
                    }
                }
            }
            best = repaired
        }

        // Strip one trailing `}` if Extra data / over-closed.
        if var candidate = best ?? Optional(json), candidate.hasSuffix("}") {
            candidate.removeLast()
            if parseJSONObject(candidate) != nil {
                return candidate
            }
        }
        return best.flatMap { parseJSONObject($0) != nil ? $0 : nil }
    }
}
