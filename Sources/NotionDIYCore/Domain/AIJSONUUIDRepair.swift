import CryptoKit
import Foundation

/// Repairs common AI tool-argument JSON issues before strict decoding.
public enum AIJSONUUIDRepair {
    public static let designUUIDKeys: Set<String> = [
        "id", "pageID", "componentID", "variantID", "linkPageID"
    ]

    private static let cornerRadiusObjectKeys = [
        "topLeft", "topRight", "bottomLeft", "bottomRight"
    ]

    private static let perCornerRadiusKeys = [
        "radiusTopLeft", "radiusTopRight", "radiusBottomLeft", "radiusBottomRight"
    ]

    public static func stableUUID(from raw: String) -> UUID {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let uuid = UUID(uuidString: trimmed) {
            return uuid
        }
        let digest = SHA256.hash(data: Data(trimmed.utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3],
                bytes[4], bytes[5], bytes[6], bytes[7],
                bytes[8], bytes[9], bytes[10], bytes[11],
                bytes[12], bytes[13], bytes[14], bytes[15]
            )
        )
    }

    public static func repair(_ value: Any, uuidKeys: Set<String> = designUUIDKeys) -> Any {
        var usedUUIDs = Set<UUID>()
        let repaired = repair(value, uuidKeys: uuidKeys, usedUUIDs: &usedUUIDs)
        return repairDesignDocumentLayout(repaired)
    }

    private static let designDoubleKeys: Set<String> = [
        "x", "y", "width", "height", "fontSize", "opacity", "strokeWidth",
        "cornerRadius", "transitionMs"
    ]

    private static func repair(
        _ value: Any,
        uuidKeys: Set<String>,
        usedUUIDs: inout Set<UUID>
    ) -> Any {
        if var dictionary = value as? [String: Any] {
            for key in dictionary.keys {
                guard let child = dictionary[key] else { continue }
                if key == "cornerRadius" {
                    if let normalized = normalizedCornerRadiusValue(child) {
                        dictionary[key] = normalized
                    } else {
                        dictionary.removeValue(forKey: key)
                    }
                } else if designDoubleKeys.contains(key) {
                    if let normalized = coercedDouble(child) {
                        dictionary[key] = normalized
                    } else if child is [Any] || child is [String: Any] {
                        dictionary.removeValue(forKey: key)
                    } else {
                        dictionary[key] = repair(child, uuidKeys: uuidKeys, usedUUIDs: &usedUUIDs)
                    }
                } else if key == "document", let string = child as? String {
                    dictionary[key] = parseEmbeddedJSONString(
                        string,
                        uuidKeys: uuidKeys,
                        usedUUIDs: &usedUUIDs
                    ) ?? string
                } else if key == "id", let string = child as? String {
                    dictionary[key] = uniqueUUIDString(from: string, usedUUIDs: &usedUUIDs).uuidString
                } else if uuidKeys.contains(key), let string = child as? String {
                    dictionary[key] = stableUUID(from: string).uuidString
                } else {
                    dictionary[key] = repair(child, uuidKeys: uuidKeys, usedUUIDs: &usedUUIDs)
                }
            }
            if dictionary["cornerRadius"] == nil,
               let radius = normalizedPerCornerRadius(from: dictionary) {
                dictionary["cornerRadius"] = radius
            }
            return dictionary
        }
        if let array = value as? [Any] {
            return array.map { repair($0, uuidKeys: uuidKeys, usedUUIDs: &usedUUIDs) }
        }
        return value
    }

    private static func uniqueUUIDString(from raw: String, usedUUIDs: inout Set<UUID>) -> UUID {
        var candidate = stableUUID(from: raw)
        if usedUUIDs.insert(candidate).inserted {
            return candidate
        }
        var attempt = 1
        while attempt < 1_000 {
            candidate = stableUUID(from: "\(raw)#\(attempt)")
            if usedUUIDs.insert(candidate).inserted {
                return candidate
            }
            attempt += 1
        }
        return candidate
    }

    private static func normalizedCornerRadius(from object: [String: Any]) -> Double {
        for key in cornerRadiusObjectKeys {
            if let value = coercedDouble(object[key]) {
                return value
            }
        }
        return 0
    }

    /// Accepts number / numeric string / `{topLeft:…}` / `[tl,tr,br,bl]` (CSS-like).
    private static func normalizedCornerRadiusValue(_ value: Any) -> Double? {
        if let number = coercedDouble(value) {
            return number
        }
        if let object = value as? [String: Any] {
            return normalizedCornerRadius(from: object)
        }
        if let array = value as? [Any] {
            let numbers = array.compactMap(coercedDouble)
            guard let first = numbers.first else { return nil }
            // Prefer a representative radius; max keeps the dominant roundness from mixed tails.
            return numbers.max() ?? first
        }
        return nil
    }

    private static func coercedDouble(_ value: Any?) -> Double? {
        let candidate: Double?
        switch value {
        case let number as Double:
            candidate = number
        case let number as Int:
            candidate = Double(number)
        case let number as Float:
            candidate = Double(number)
        case let number as NSNumber:
            // Avoid turning bools into 0/1 unintentionally when possible — NSNumber bridges Bool too.
            let objCType = String(cString: number.objCType)
            if objCType == "B" || objCType == "c" {
                return nil
            }
            candidate = number.doubleValue
        case let text as String:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return nil }
            if trimmed.hasPrefix("$") { return nil }
            candidate = Double(trimmed)
        default:
            return nil
        }
        guard let candidate, candidate.isFinite else { return nil }
        return candidate
    }

    private static func normalizedPerCornerRadius(from dictionary: [String: Any]) -> Double? {
        for key in perCornerRadiusKeys {
            if let value = coercedDouble(dictionary[key]) {
                return value
            }
        }
        return nil
    }

    private static func parseEmbeddedJSONString(
        _ string: String,
        uuidKeys: Set<String>,
        usedUUIDs: inout Set<UUID>
    ) -> Any? {
        var current = string.trimmingCharacters(in: .whitespacesAndNewlines)
        for _ in 0 ..< 4 {
            guard let data = current.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data)
            else {
                return nil
            }
            if let nested = parsed as? String {
                current = nested
                continue
            }
            return repair(parsed, uuidKeys: uuidKeys, usedUUIDs: &usedUUIDs)
        }
        return nil
    }

    /// Fills missing DesignNode layout / children, and promotes a lone Screen child when root lacks geometry.
    private static func repairDesignDocumentLayout(_ value: Any) -> Any {
        guard var top = value as? [String: Any] else { return value }
        if var document = top["document"] as? [String: Any] {
            document = hoistDocumentKeysFromRoot(document)
            let knownComponentIDs = componentIDSet(from: document)
            if let root = document["root"] as? [String: Any] {
                document["root"] = demoteInvalidInstances(
                    repairDesignNodeTree(promoteRootIfNeeded(root)),
                    knownComponentIDs: knownComponentIDs
                )
            }
            if document["schemaVersion"] == nil {
                document["schemaVersion"] = DesignDocument.currentSchemaVersion
            }
            top["document"] = document
            return top
        }
        if top["root"] != nil {
            var document = hoistDocumentKeysFromRoot(top)
            let knownComponentIDs = componentIDSet(from: document)
            if let root = document["root"] as? [String: Any] {
                document["root"] = demoteInvalidInstances(
                    repairDesignNodeTree(promoteRootIfNeeded(root)),
                    knownComponentIDs: knownComponentIDs
                )
            }
            if document["schemaVersion"] == nil {
                document["schemaVersion"] = DesignDocument.currentSchemaVersion
            }
            return document
        }
        return value
    }

    private static func componentIDSet(from document: [String: Any]) -> Set<String> {
        guard let components = document["components"] as? [[String: Any]] else { return [] }
        var ids = Set<String>()
        for component in components {
            if let id = component["id"] as? String {
                ids.insert(id.lowercased())
            }
        }
        return ids
    }

    /// `instance` without a resolvable `componentID` becomes a normal frame/rect.
    /// (node.id is the node's own identity — it cannot stand in for a library component reference.)
    private static func demoteInvalidInstances(
        _ node: [String: Any],
        knownComponentIDs: Set<String>
    ) -> [String: Any] {
        var result = node
        if let children = result["children"] as? [[String: Any]] {
            result["children"] = children.map {
                demoteInvalidInstances($0, knownComponentIDs: knownComponentIDs)
            }
        } else if let children = result["children"] as? [Any] {
            result["children"] = children.map { child -> Any in
                if let object = child as? [String: Any] {
                    return demoteInvalidInstances(object, knownComponentIDs: knownComponentIDs)
                }
                return child
            }
        }

        guard (result["type"] as? String)?.lowercased() == DesignNodeType.instance.rawValue else {
            return result
        }

        let rawComponentID = (result["componentID"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let hasResolvableComponent: Bool = {
            guard let rawComponentID, !rawComponentID.isEmpty else { return false }
            guard UUID(uuidString: rawComponentID) != nil else { return false }
            return knownComponentIDs.contains(rawComponentID.lowercased())
        }()

        guard !hasResolvableComponent else { return result }

        let hasChildren: Bool = {
            if let children = result["children"] as? [Any] { return !children.isEmpty }
            return false
        }()
        result["type"] = hasChildren ? DesignNodeType.frame.rawValue : DesignNodeType.rect.rawValue
        result.removeValue(forKey: "componentID")
        result.removeValue(forKey: "variantID")
        return result
    }

    /// After closing a dangling `children` array, document keys may land inside `root`.
    private static func hoistDocumentKeysFromRoot(_ document: [String: Any]) -> [String: Any] {
        var result = document
        guard var root = result["root"] as? [String: Any] else { return result }
        let hoistKeys = ["schemaVersion", "tokens", "numberTokens", "components"]
        for key in hoistKeys {
            guard let value = root.removeValue(forKey: key) else { continue }
            if result[key] == nil {
                result[key] = value
            }
        }
        result["root"] = root
        return result
    }

    private static func promoteRootIfNeeded(_ root: [String: Any]) -> [String: Any] {
        let missingLayout =
            root["x"] == nil || root["y"] == nil || root["width"] == nil || root["height"] == nil
        guard missingLayout else { return root }
        guard let children = root["children"] as? [[String: Any]],
              children.count == 1,
              let screen = children.first,
              (screen["type"] as? String) == "frame",
              screen["x"] != nil, screen["y"] != nil,
              screen["width"] != nil, screen["height"] != nil
        else {
            return root
        }
        return screen
    }

    private static func repairDesignNodeTree(_ node: [String: Any]) -> [String: Any] {
        var result = node
        let rawType = (result["type"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let rawType, !rawType.isEmpty {
            let lowered = rawType.lowercased()
            result["type"] = DesignNodeType.normalized(from: lowered).rawValue
            if ["arc", "circle", "ellipse", "oval"].contains(lowered) {
                let width = doubleValue(result["width"]) ?? 40
                let height = doubleValue(result["height"]) ?? width
                if result["height"] == nil {
                    result["height"] = height
                }
                if result["width"] == nil {
                    result["width"] = width
                }
                if result["cornerRadius"] == nil {
                    result["cornerRadius"] = min(width, height) / 2
                }
            }
        }

        // Recurse children first so leaf inference can inspect empty arrays.
        if result["children"] == nil {
            result["children"] = [Any]()
        } else if let children = result["children"] as? [[String: Any]] {
            result["children"] = children.map { repairDesignNodeTree($0) }
        } else if let children = result["children"] as? [Any] {
            result["children"] = children.map { child -> Any in
                if let object = child as? [String: Any] {
                    return repairDesignNodeTree(object)
                }
                return child
            }
        }

        result["type"] = inferredDesignNodeType(result).rawValue

        if result["x"] == nil { result["x"] = 0.0 }
        if result["y"] == nil { result["y"] = 0.0 }
        if result["width"] == nil { result["width"] = 390.0 }
        if result["height"] == nil { result["height"] = 844.0 }
        result = normalizeTypographyFields(result)
        return result
    }

    /// Shape-based type inference for messy model output (missing/wrong `type`).
    ///
    /// Priority:
    /// 1. `componentID` → instance
    /// 2. non-empty `text` + no children → text (even if model said frame/rect)
    /// 3. has children → frame
    /// 4. explicit normalized type when present
    /// 5. styled leaf (fill/stroke/radius) → rect
    /// 6. default frame
    private static func inferredDesignNodeType(_ node: [String: Any]) -> DesignNodeType {
        let childrenEmpty: Bool = {
            if let children = node["children"] as? [Any] { return children.isEmpty }
            return true
        }()
        let textContent = (node["text"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasText = !textContent.isEmpty
        let hasComponentID: Bool = {
            guard let raw = node["componentID"] as? String else { return false }
            return !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }()

        if hasComponentID {
            return .instance
        }
        if hasText && childrenEmpty {
            return .text
        }
        if !childrenEmpty {
            return .frame
        }

        if let raw = node["type"] as? String,
           !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let normalized = DesignNodeType.normalized(from: raw)
            if normalized == .text && !hasText {
                // Empty text leaf with a text type but chrome → treat as rect if styled.
                return looksStyledLeaf(node) ? .rect : .text
            }
            if normalized == .instance && !hasComponentID {
                return .rect
            }
            return normalized
        }

        return looksStyledLeaf(node) ? .rect : .frame
    }

    private static func looksStyledLeaf(_ node: [String: Any]) -> Bool {
        if node["fill"] != nil { return true }
        if node["stroke"] != nil { return true }
        if node["cornerRadius"] != nil { return true }
        if node["hoverFill"] != nil || node["pressFill"] != nil { return true }
        return false
    }

    private static func normalizeTypographyFields(_ node: [String: Any]) -> [String: Any] {
        var result = node
        if result["fontWeight"] == nil, let weight = result["weight"] {
            result["fontWeight"] = weight
        }
        if let weight = result["fontWeight"] {
            if let normalized = normalizedFontWeight(weight) {
                result["fontWeight"] = normalized
            } else {
                result.removeValue(forKey: "fontWeight")
            }
        }
        if result["textAlign"] == nil, let align = result["align"] {
            result["textAlign"] = align
        }
        result.removeValue(forKey: "align")
        if let align = result["textAlign"] {
            if let normalized = normalizedTextAlign(align) {
                result["textAlign"] = normalized
            } else {
                result.removeValue(forKey: "textAlign")
            }
        }
        if let family = result["fontFamily"] as? String {
            let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                result.removeValue(forKey: "fontFamily")
            } else {
                result["fontFamily"] = trimmed
            }
        }
        return result
    }

    private static func normalizedFontWeight(_ value: Any) -> String? {
        switch value {
        case let text as String:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case let number as Int:
            return String(number)
        case let number as Double:
            return String(Int(number.rounded()))
        case let number as NSNumber:
            return String(number.intValue)
        default:
            return nil
        }
    }

    private static func normalizedTextAlign(_ value: Any) -> String? {
        let raw: String
        switch value {
        case let text as String:
            raw = text
        default:
            return nil
        }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "left", "start":
            return "left"
        case "center", "centre", "middle":
            return "center"
        case "right", "end":
            return "right"
        case "justify":
            return "justify"
        case "":
            return nil
        default:
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        coercedDouble(value)
    }
}
