import Foundation

public enum LegacyDesignDocumentDecoder {
    // Registered kind aliases per spec §7.1
    private static let frameAliases: Set<String> = ["container", "group", "stack", "screen"]
    private static let textAliases: Set<String> = ["label", "title", "paragraph", "caption"]
    private static let rectAliases: Set<String> = [
        "rectangle", "box", "button", "shape", "circle", "ellipse", "image", "icon"
    ]

    private static let knownUUIDFields: Set<String> = [
        "id", "pageID", "componentID", "variantID", "linkPageID"
    ]

    public static func decode(
        object: [String: Any],
        syntaxDiagnostics: [DesignDecodeDiagnostic]
    ) -> DesignDecodeOutcome {
        var diagnostics = syntaxDiagnostics
        var recoveryCount = diagnostics.filter { $0.severity == .warning }.count
        var normalizationCount = diagnostics.filter { $0.severity == .info }.count

        // 1. Require pageID and document
        guard let pageIDStr = object["pageID"] as? String else {
            return .rejected(
                source: .legacyDocument,
                diagnostics: diagnostics + [
                    DesignDecodeDiagnostic(
                        code: "legacy.missingPageID",
                        severity: .error,
                        path: "$.pageID",
                        message: "Legacy input is missing pageID."
                    )
                ]
            )
        }

        guard let documentRaw = object["document"] else {
            return .rejected(
                source: .legacyDocument,
                diagnostics: diagnostics + [
                    DesignDecodeDiagnostic(
                        code: "legacy.missingDocument",
                        severity: .error,
                        path: "$.document",
                        message: "Legacy input is missing document."
                    )
                ]
            )
        }

        guard let pageID = UUID(uuidString: pageIDStr) else {
            return .rejected(
                source: .legacyDocument,
                diagnostics: diagnostics + [
                    DesignDecodeDiagnostic(
                        code: "legacy.invalidUUID",
                        severity: .error,
                        path: "$.pageID",
                        message: "pageID is not a valid UUID: \(pageIDStr)"
                    )
                ]
            )
        }

        // 2. Accept document as object or string
        var documentDict: [String: Any]
        if let docDict = documentRaw as? [String: Any] {
            documentDict = docDict
        } else if let docString = documentRaw as? String {
            // Accept as recovery: parse the nested JSON string
            guard let data = docString.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .rejected(
                    source: .legacyDocument,
                    diagnostics: diagnostics + [
                        DesignDecodeDiagnostic(
                            code: "legacy.nestedDocumentParseFailure",
                            severity: .error,
                            path: "$.document",
                            message: "Nested document string could not be parsed as JSON."
                        )
                    ]
                )
            }
            documentDict = parsed
            diagnostics.append(DesignDecodeDiagnostic(
                code: "legacy.nestedDocumentString",
                severity: .warning,
                path: "$.document",
                message: "Document was a JSON string; parsed successfully."
            ))
            recoveryCount += 1
        } else {
            return .rejected(
                source: .legacyDocument,
                diagnostics: diagnostics + [
                    DesignDecodeDiagnostic(
                        code: "legacy.invalidDocumentType",
                        severity: .error,
                        path: "$.document",
                        message: "Document must be an object or a JSON string."
                    )
                ]
            )
        }

        // 3. Raw-tree inspection
        let rawErrors = inspectRawTree(documentDict)
        if !rawErrors.isEmpty {
            return .rejected(
                source: .legacyDocument,
                diagnostics: diagnostics + rawErrors
            )
        }

        // 4. Normalize numeric strings and registered kind aliases
        let normalizeResult = normalizeLegacyTree(&documentDict)
        normalizationCount += normalizeResult.normalizationCount
        diagnostics.append(contentsOf: normalizeResult.diagnostics)

        // 5. Re-serialize and decode with JSONDecoder
        guard let normalizedData = try? JSONSerialization.data(withJSONObject: documentDict) else {
            return .rejected(
                source: .legacyDocument,
                diagnostics: diagnostics + [
                    DesignDecodeDiagnostic(
                        code: "json.invalid",
                        severity: .error,
                        path: "$.document",
                        message: "Normalized document could not be serialized."
                    )
                ]
            )
        }

        do {
            let document = try JSONDecoder().decode(DesignDocument.self, from: normalizedData)
            let changeSet = DesignChangeSet(pageID: pageID, document: document)

            // 6. Run DesignChangeSetValidator
            switch DesignChangeSetValidator.validate(changeSet, selectedPageID: pageID) {
            case .success:
                break
            case .failure(let error):
                return .rejected(
                    source: .legacyDocument,
                    diagnostics: diagnostics + [
                        DesignDecodeDiagnostic(
                            code: "domain.validation",
                            severity: .error,
                            path: "$",
                            message: "Validation failed: \(error)"
                        )
                    ]
                )
            }

            let hasRecovery = diagnostics.contains { $0.severity == .warning }
            let hasNormalization = diagnostics.contains { $0.severity == .info }
            let disposition: DesignDecodeDisposition = hasRecovery
                ? .recovered
                : (hasNormalization ? .normalized : .strict)

            let nodeCount = countNodes(document.root)

            return DesignDecodeOutcome(
                source: .legacyDocument,
                disposition: disposition,
                changeSet: changeSet,
                diagnostics: diagnostics.sorted { ($0.path, $0.code) < ($1.path, $1.code) },
                metrics: DesignDecodeMetrics(
                    nodeCount: nodeCount,
                    normalizationCount: normalizationCount,
                    recoveryCount: recoveryCount,
                    errorCount: 0
                )
            )
        } catch {
            return .rejected(
                source: .legacyDocument,
                diagnostics: diagnostics + [
                    DesignDecodeDiagnostic(
                        code: "json.invalid",
                        severity: .error,
                        path: "$.document",
                        message: "Document could not be decoded: \(DesignChangeSetDecoding.formatDecodingError(error))"
                    )
                ]
            )
        }
    }

    // MARK: - Raw-tree inspection

    private static func inspectRawTree(_ document: [String: Any]) -> [DesignDecodeDiagnostic] {
        var errors: [DesignDecodeDiagnostic] = []
        var seenIDs = Set<String>()

        // Validate document metadata UUIDs — format only, NOT added to seenIDs.
        for field in ["id", "pageID"] {
            if let value = document[field] as? String {
                if UUID(uuidString: value) == nil {
                    errors.append(DesignDecodeDiagnostic(
                        code: "legacy.invalidUUID",
                        severity: .error,
                        path: "$.\(field)",
                        message: "\(field) is not a valid UUID: \(value)"
                    ))
                }
            }
        }

        // Inspect root node
        if let root = document["root"] as? [String: Any] {
            inspectNode(root, path: "$.root", seenIDs: &seenIDs, errors: &errors)
        }

        // Inspect component nodes
        if let components = document["components"] as? [[String: Any]] {
            for (i, comp) in components.enumerated() {
                let compPath = "$.components[\(i)]"
                if let compID = comp["id"] as? String {
                    checkUUID(compID, path: "\(compPath).id", seenIDs: &seenIDs, errors: &errors)
                }
                if let root = comp["root"] as? [String: Any] {
                    inspectNode(root, path: "\(compPath).root", seenIDs: &seenIDs, errors: &errors)
                }
                if let variants = comp["variants"] as? [[String: Any]] {
                    for (vi, variant) in variants.enumerated() {
                        let vPath = "\(compPath).variants[\(vi)]"
                        if let vID = variant["id"] as? String {
                            checkUUID(vID, path: "\(vPath).id", seenIDs: &seenIDs, errors: &errors)
                        }
                        if let vRoot = variant["root"] as? [String: Any] {
                            inspectNode(vRoot, path: "\(vPath).root", seenIDs: &seenIDs, errors: &errors)
                        }
                    }
                }
            }
        }

        // Inspect token IDs
        if let tokens = document["tokens"] as? [[String: Any]] {
            for (i, token) in tokens.enumerated() {
                if let tokenID = token["id"] as? String {
                    checkUUID(tokenID, path: "$.tokens[\(i)].id", seenIDs: &seenIDs, errors: &errors)
                }
            }
        }
        if let numberTokens = document["numberTokens"] as? [[String: Any]] {
            for (i, token) in numberTokens.enumerated() {
                if let tokenID = token["id"] as? String {
                    checkUUID(tokenID, path: "$.numberTokens[\(i)].id", seenIDs: &seenIDs, errors: &errors)
                }
            }
        }

        return errors.sorted { ($0.path, $0.code) < ($1.path, $1.code) }
    }

    private static func inspectNode(
        _ node: [String: Any],
        path: String,
        seenIDs: inout Set<String>,
        errors: inout [DesignDecodeDiagnostic]
    ) {
        // Check UUID
        if let nodeID = node["id"] as? String {
            checkUUID(nodeID, path: "\(path).id", seenIDs: &seenIDs, errors: &errors)
        }

        // Check type
        if let type = node["type"] as? String {
            let normalized = type.lowercased()
            let allowed: Set<String> = [
                "frame", "text", "rect", "instance",
                "container", "group", "stack", "screen",
                "label", "title", "paragraph", "caption",
                "rectangle", "box", "button", "shape", "circle", "ellipse", "image", "icon"
            ]
            if !allowed.contains(normalized) {
                errors.append(DesignDecodeDiagnostic(
                    code: "legacy.unknownNodeType",
                    severity: .error,
                    path: "\(path).type",
                    message: "Unknown node type: \(type)"
                ))
            }
        }

        // Check geometry
        let geometryFields = ["x", "y", "width", "height"]
        for field in geometryFields {
            if node[field] == nil {
                errors.append(DesignDecodeDiagnostic(
                    code: "legacy.missingGeometry",
                    severity: .error,
                    path: "\(path).\(field)",
                    message: "Missing required geometry field: \(field)"
                ))
            }
        }

        // Check children exists
        if node["children"] == nil {
            errors.append(DesignDecodeDiagnostic(
                code: "legacy.missingChildren",
                severity: .error,
                path: "\(path).children",
                message: "Node is missing children array."
            ))
        }

        // Check cornerRadius for lossy array/object
        if let cr = node["cornerRadius"] {
            if cr is [Any] || cr is [String: Any] {
                errors.append(DesignDecodeDiagnostic(
                    code: "legacy.lossyCornerRadius",
                    severity: .error,
                    path: "\(path).cornerRadius",
                    message: "Corner radius is an array or object; converting to a single value would lose information."
                ))
            }
        }

        // Check per-corner radius keys — reject to avoid silent data loss
        let perCornerKeys = ["radiusTopLeft", "radiusTopRight", "radiusBottomLeft", "radiusBottomRight"]
        for key in perCornerKeys {
            if node[key] != nil {
                errors.append(DesignDecodeDiagnostic(
                    code: "legacy.lossyCornerRadius",
                    severity: .error,
                    path: "\(path).\(key)",
                    message: "Per-corner radius key '\(key)' would lose information if collapsed to a single value."
                ))
            }
        }

        // Check instance references
        if let type = node["type"] as? String, type.lowercased() == "instance" {
            if let compID = node["componentID"] as? String {
                if UUID(uuidString: compID) == nil {
                    errors.append(DesignDecodeDiagnostic(
                        code: "legacy.invalidUUID",
                        severity: .error,
                        path: "\(path).componentID",
                        message: "componentID is not a valid UUID: \(compID)"
                    ))
                }
            }
            if let varID = node["variantID"] as? String {
                if UUID(uuidString: varID) == nil {
                    errors.append(DesignDecodeDiagnostic(
                        code: "legacy.invalidUUID",
                        severity: .error,
                        path: "\(path).variantID",
                        message: "variantID is not a valid UUID: \(varID)"
                    ))
                }
            }
            // Check instance has componentID
            if node["componentID"] == nil {
                // This is a warning, not an error - the existing code demotes these
                // But per spec, unresolved instances should be rejected
                errors.append(DesignDecodeDiagnostic(
                    code: "legacy.unresolvedInstance",
                    severity: .error,
                    path: "\(path).componentID",
                    message: "Instance node is missing componentID."
                ))
            }
        }

        // Check linkPageID
        if let linkPageID = node["linkPageID"] as? String {
            if UUID(uuidString: linkPageID) == nil {
                errors.append(DesignDecodeDiagnostic(
                    code: "legacy.invalidUUID",
                    severity: .error,
                    path: "\(path).linkPageID",
                    message: "linkPageID is not a valid UUID: \(linkPageID)"
                ))
            }
        }

        // Recurse into children
        if let children = node["children"] as? [[String: Any]] {
            for (i, child) in children.enumerated() {
                inspectNode(child, path: "\(path).children[\(i)]", seenIDs: &seenIDs, errors: &errors)
            }
        }
    }

    private static func checkUUID(
        _ value: String,
        path: String,
        seenIDs: inout Set<String>,
        errors: inout [DesignDecodeDiagnostic]
    ) {
        if UUID(uuidString: value) == nil {
            errors.append(DesignDecodeDiagnostic(
                code: "legacy.invalidUUID",
                severity: .error,
                path: path,
                message: "Not a valid UUID: \(value)"
            ))
            return
        }
        let normalized = value.uppercased()
        if seenIDs.contains(normalized) {
            errors.append(DesignDecodeDiagnostic(
                code: "legacy.duplicateID",
                severity: .error,
                path: path,
                message: "Duplicate ID: \(value)"
            ))
        }
        seenIDs.insert(normalized)
    }

    // MARK: - Normalization

    private struct NormalizeResult {
        let diagnostics: [DesignDecodeDiagnostic]
        let normalizationCount: Int
    }

    private static func normalizeLegacyTree(_ dict: inout [String: Any]) -> NormalizeResult {
        var diagnostics: [DesignDecodeDiagnostic] = []
        var count = 0

        if var root = dict["root"] as? [String: Any] {
            normalizeNode(&root, path: "$.root", diagnostics: &diagnostics, count: &count)
            dict["root"] = root
        }

        if var components = dict["components"] as? [[String: Any]] {
            for i in 0..<components.count {
                if var root = components[i]["root"] as? [String: Any] {
                    normalizeNode(&root, path: "$.components[\(i)].root", diagnostics: &diagnostics, count: &count)
                    components[i]["root"] = root
                }
                if var variants = components[i]["variants"] as? [[String: Any]] {
                    for vi in 0..<variants.count {
                        if var vRoot = variants[vi]["root"] as? [String: Any] {
                            normalizeNode(&vRoot, path: "$.components[\(i)].variants[\(vi)].root", diagnostics: &diagnostics, count: &count)
                            variants[vi]["root"] = vRoot
                        }
                    }
                    components[i]["variants"] = variants
                }
            }
            dict["components"] = components
        }

        // Normalize numberTokens[].value
        if var tokens = dict["numberTokens"] as? [[String: Any]] {
            for i in 0..<tokens.count {
                if let str = tokens[i]["value"] as? String,
                   let num = Double(str),
                   num.isFinite
                {
                    tokens[i]["value"] = num
                    diagnostics.append(DesignDecodeDiagnostic(
                        code: "normalize.numberString",
                        severity: .info,
                        path: "$.numberTokens[\(i)].value",
                        message: "Converted numeric string to number.",
                        before: str,
                        after: String(num)
                    ))
                    count += 1
                }
            }
            dict["numberTokens"] = tokens
        }

        return NormalizeResult(diagnostics: diagnostics, normalizationCount: count)
    }

    private static func normalizeNode(
        _ node: inout [String: Any],
        path: String,
        diagnostics: inout [DesignDecodeDiagnostic],
        count: inout Int
    ) {
        // Normalize numeric strings at documented numeric fields
        let numericFields = ["x", "y", "width", "height", "fontSize", "opacity",
                             "strokeWidth", "cornerRadius", "transitionMs"]
        for field in numericFields {
            if let str = node[field] as? String,
               let num = Double(str),
               num.isFinite
            {
                let before = str
                node[field] = num
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "normalize.numberString",
                    severity: .info,
                    path: "\(path).\(field)",
                    message: "Converted numeric string to number.",
                    before: before,
                    after: String(num)
                ))
                count += 1
            }
        }

        // Normalize registered kind aliases
        if let type = node["type"] as? String {
            let lowered = type.lowercased()
            if frameAliases.contains(lowered) {
                node["type"] = "frame"
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "normalize.kindAlias",
                    severity: .info,
                    path: "\(path).type",
                    message: "Mapped kind alias to frame.",
                    before: type,
                    after: "frame"
                ))
                count += 1
            } else if textAliases.contains(lowered) {
                node["type"] = "text"
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "normalize.kindAlias",
                    severity: .info,
                    path: "\(path).type",
                    message: "Mapped kind alias to text.",
                    before: type,
                    after: "text"
                ))
                count += 1
            } else if rectAliases.contains(lowered) {
                node["type"] = "rect"
                diagnostics.append(DesignDecodeDiagnostic(
                    code: "normalize.kindAlias",
                    severity: .info,
                    path: "\(path).type",
                    message: "Mapped kind alias to rect.",
                    before: type,
                    after: "rect"
                ))
                count += 1
            }
        }

        // Normalize responsive overrides (phone/tablet/desktop for legacy)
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

        // Recurse into children
        if var children = node["children"] as? [[String: Any]] {
            for i in 0..<children.count {
                normalizeNode(&children[i], path: "\(path).children[\(i)]", diagnostics: &diagnostics, count: &count)
            }
            node["children"] = children
        }
    }

    // MARK: - Helpers

    private static func countNodes(_ node: DesignNode) -> Int {
        1 + node.children.reduce(0) { $0 + countNodes($1) }
    }
}
