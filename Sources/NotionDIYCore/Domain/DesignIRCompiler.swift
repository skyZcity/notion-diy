import Foundation

public enum DesignIRCompiler {
    public static func compile(
        _ ir: DesignIR,
        diagnostics: [DesignDecodeDiagnostic] = []
    ) -> DesignDecodeOutcome {
        var errors: [DesignDecodeDiagnostic] = []
        var warnings: [DesignDecodeDiagnostic] = []
        var infos: [DesignDecodeDiagnostic] = []
        for d in diagnostics {
            switch d.severity {
            case .error: errors.append(d)
            case .warning: warnings.append(d)
            case .info: infos.append(d)
            }
        }
        infos.append(contentsOf: tokenNameNormalizationDiagnostics(for: ir))

        let graphErrors = validateGraph(ir)
        if !errors.isEmpty || !graphErrors.isEmpty {
            let allDiagnostics = (errors + graphErrors + warnings + infos)
                .sorted { ($0.path, $0.code) < ($1.path, $1.code) }
            return DesignDecodeOutcome(
                source: .designIR,
                disposition: .rejected,
                changeSet: nil,
                diagnostics: allDiagnostics,
                metrics: DesignDecodeMetrics(
                    nodeCount: 0,
                    normalizationCount: allDiagnostics.filter { $0.severity == .info }.count,
                    recoveryCount: allDiagnostics.filter { $0.severity == .warning }.count,
                    errorCount: allDiagnostics.filter { $0.severity == .error }.count
                )
            )
        }

        let compiled = compileDocument(ir, existingWarnings: warnings, existingInfos: infos)
        switch compiled {
        case .success(let result):
            let sortedDiags = result.diagnostics.sorted { ($0.path, $0.code) < ($1.path, $1.code) }
            let hasRecovery = sortedDiags.contains { $0.severity == .warning }
            let hasNormalization = sortedDiags.contains { $0.severity == .info }
            let disposition: DesignDecodeDisposition = hasRecovery ? .recovered : (hasNormalization ? .normalized : .strict)
            return DesignDecodeOutcome(
                source: .designIR,
                disposition: disposition,
                changeSet: DesignChangeSet(pageID: ir.pageID, document: result.document),
                diagnostics: sortedDiags,
                metrics: DesignDecodeMetrics(
                    nodeCount: result.nodeCount,
                    normalizationCount: sortedDiags.filter { $0.severity == .info }.count,
                    recoveryCount: sortedDiags.filter { $0.severity == .warning }.count,
                    errorCount: 0
                )
            )
        case .failure(let compileErrors):
            let allDiagnostics = (errors + compileErrors + warnings + infos)
                .sorted { ($0.path, $0.code) < ($1.path, $1.code) }
            return DesignDecodeOutcome(
                source: .designIR,
                disposition: .rejected,
                changeSet: nil,
                diagnostics: allDiagnostics,
                metrics: DesignDecodeMetrics(
                    nodeCount: 0,
                    normalizationCount: allDiagnostics.filter { $0.severity == .info }.count,
                    recoveryCount: allDiagnostics.filter { $0.severity == .warning }.count,
                    errorCount: allDiagnostics.filter { $0.severity == .error }.count
                )
            )
        }
    }

    // MARK: - Deterministic identifiers

    private static func identifier(
        pageID: UUID,
        category: String,
        key: String
    ) -> UUID {
        AIJSONUUIDRepair.stableUUID(
            from: "design-ir-v1:\(pageID.uuidString.lowercased()):\(category):\(key)"
        )
    }

    // MARK: - Graph validation

    private static func validateGraph(_ ir: DesignIR) -> [DesignDecodeDiagnostic] {
        var errors: [DesignDecodeDiagnostic] = []

        // Build node index
        var nodeIndex: [String: Int] = [:]
        for (i, node) in ir.nodes.enumerated() {
            let key = node.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty {
                errors.append(diagnostic("graph.duplicateKey", "$.nodes[\(i)].key", "Node key is empty."))
                continue
            }
            if nodeIndex[key] != nil {
                errors.append(diagnostic("graph.duplicateKey", "$.nodes[\(i)].key", "Duplicate node key: \(key)."))
            } else {
                nodeIndex[key] = i
            }
        }

        // Build component index
        var componentIndex: [String: Int] = [:]
        for (i, comp) in ir.components.enumerated() {
            let key = comp.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty {
                errors.append(diagnostic("graph.duplicateKey", "$.components[\(i)].key", "Component key is empty."))
                continue
            }
            if componentIndex[key] != nil {
                errors.append(diagnostic("graph.duplicateKey", "$.components[\(i)].key", "Duplicate component key: \(key)."))
            } else {
                componentIndex[key] = i
            }
        }

        // Build variant index
        var variantIndex: [String: Set<String>] = [:]
        for (ci, comp) in ir.components.enumerated() {
            let cKey = comp.key.trimmingCharacters(in: .whitespacesAndNewlines)
            for (vi, variant) in comp.variants.enumerated() {
                let vKey = variant.key.trimmingCharacters(in: .whitespacesAndNewlines)
                if vKey.isEmpty {
                    errors.append(diagnostic("graph.duplicateKey", "$.components[\(ci)].variants[\(vi)].key", "Variant key is empty."))
                    continue
                }
                if variantIndex[cKey]?.contains(vKey) == true {
                    errors.append(diagnostic("graph.duplicateKey", "$.components[\(ci)].variants[\(vi)].key", "Duplicate variant key: \(vKey) in component \(cKey)."))
                } else {
                    if variantIndex[cKey] == nil { variantIndex[cKey] = [] }
                    variantIndex[cKey]!.insert(vKey)
                }
            }
        }

        // Build token indexes and reject ambiguous references before assigning IDs.
        var colorTokenIndex: [String: Int] = [:]
        for (i, token) in ir.colorTokens.enumerated() {
            let key = token.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty || colorTokenIndex[key] != nil {
                errors.append(diagnostic(
                    "graph.duplicateKey",
                    "$.colorTokens[\(i)].key",
                    key.isEmpty ? "Color token key is empty." : "Duplicate color token key: \(key)."
                ))
            } else {
                colorTokenIndex[key] = i
            }
        }

        var numberTokenIndex: [String: Int] = [:]
        for (i, token) in ir.numberTokens.enumerated() {
            let key = token.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty || numberTokenIndex[key] != nil {
                errors.append(diagnostic(
                    "graph.duplicateKey",
                    "$.numberTokens[\(i)].key",
                    key.isEmpty ? "Number token key is empty." : "Duplicate number token key: \(key)."
                ))
            } else {
                numberTokenIndex[key] = i
            }
        }

        guard errors.isEmpty else { return errors }

        for (nodeIndex, node) in ir.nodes.enumerated() {
            if let bindings = node.numberBindings {
                let references: [(String, String?)] = [
                    ("x", bindings.x),
                    ("y", bindings.y),
                    ("width", bindings.width),
                    ("height", bindings.height),
                    ("fontSize", bindings.fontSize),
                    ("cornerRadius", bindings.cornerRadius),
                ]
                for (field, reference) in references {
                    guard let key = tokenReferenceKey(reference) else { continue }
                    if numberTokenIndex[key] == nil {
                        errors.append(diagnostic(
                            "graph.unknownNumberToken",
                            "$.nodes[\(nodeIndex)].numberBindings.\(field)",
                            "Number token key '\(key)' was not found."
                        ))
                    }
                }
            }

            if let style = node.style {
                let references: [(String, String?)] = [
                    ("fill", style.fill),
                    ("hoverFill", style.hoverFill),
                    ("pressFill", style.pressFill),
                    ("stroke", style.stroke),
                ]
                for (field, reference) in references {
                    guard let key = colorTokenReferenceKey(reference) else { continue }
                    if colorTokenIndex[key] == nil {
                        errors.append(diagnostic(
                            "graph.unknownColorToken",
                            "$.nodes[\(nodeIndex)].style.\(field)",
                            "Color token key '\(key)' was not found."
                        ))
                    }
                }
            }
        }

        guard errors.isEmpty else { return errors }

        // Check root exists and is a frame
        let rootKey = ir.root.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let _ = nodeIndex[rootKey] else {
            return [diagnostic("graph.unknownRoot", "$.root", "Root key '\(rootKey)' does not match any node.")]
        }
        if ir.nodes[nodeIndex[rootKey]!].kind != .frame {
            return [diagnostic("graph.rootNotFrame", "$.root", "Root node '\(rootKey)' must be a frame.")]
        }

        // Traverse document root
        var ownerMap: [String: String] = [:]
        var rootOwnerMap: [String: String] = [:]
        var globalVisited = Set<String>()
        var visiting = Set<String>()
        let docRootID = "__doc__"
        traverseNodeTree(
            key: rootKey,
            rootOwner: docRootID,
            ir: ir,
            nodeIndex: nodeIndex,
            ownerMap: &ownerMap,
            rootOwnerMap: &rootOwnerMap,
            globalVisited: &globalVisited,
            visiting: &visiting,
            pathPrefix: "$",
            errors: &errors
        )

        // Traverse component and variant roots
        for (ci, comp) in ir.components.enumerated() {
            let compKey = comp.key.trimmingCharacters(in: .whitespacesAndNewlines)
            let compRootKey = comp.root.trimmingCharacters(in: .whitespacesAndNewlines)
            guard nodeIndex[compRootKey] != nil else {
                errors.append(diagnostic("graph.unknownNode", "$.components[\(ci)].root", "Component root '\(compRootKey)' does not match any node."))
                continue
            }
            visiting.removeAll()
            traverseNodeTree(
                key: compRootKey,
                rootOwner: "comp:\(compKey)",
                ir: ir,
                nodeIndex: nodeIndex,
                ownerMap: &ownerMap,
                rootOwnerMap: &rootOwnerMap,
                globalVisited: &globalVisited,
                visiting: &visiting,
                pathPrefix: "$.components[\(ci)]",
                errors: &errors
            )
            for (vi, variant) in comp.variants.enumerated() {
                let vKey = variant.key.trimmingCharacters(in: .whitespacesAndNewlines)
                let vRootKey = variant.root.trimmingCharacters(in: .whitespacesAndNewlines)
                guard nodeIndex[vRootKey] != nil else {
                    errors.append(diagnostic("graph.unknownNode", "$.components[\(ci)].variants[\(vi)].root", "Variant root '\(vRootKey)' does not match any node."))
                    continue
                }
                visiting.removeAll()
                traverseNodeTree(
                    key: vRootKey,
                    rootOwner: "variant:\(compKey):\(vKey)",
                    ir: ir,
                    nodeIndex: nodeIndex,
                    ownerMap: &ownerMap,
                    rootOwnerMap: &rootOwnerMap,
                    globalVisited: &globalVisited,
                    visiting: &visiting,
                    pathPrefix: "$.components[\(ci)].variants[\(vi)]",
                    errors: &errors
                )
            }
        }

        // Check for orphan nodes
        for (i, node) in ir.nodes.enumerated() {
            let key = node.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if !globalVisited.contains(key) {
                errors.append(diagnostic("graph.orphanNode", "$.nodes[\(i)]", "Node '\(key)' is not reachable from the document root, any component root, or any variant root."))
            }
        }

        // Validate instance references
        for (i, node) in ir.nodes.enumerated() {
            let key = node.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if node.kind == .instance {
                guard let instRef = node.instance else {
                    errors.append(diagnostic("graph.instanceReferenceMissing", "$.nodes[\(i)]", "Instance node '\(key)' has no component reference."))
                    continue
                }
                let compKey = instRef.component.trimmingCharacters(in: .whitespacesAndNewlines)
                guard componentIndex[compKey] != nil else {
                    errors.append(diagnostic("graph.unknownComponent", "$.nodes[\(i)].instance.component", "Instance '\(key)' references unknown component '\(compKey)'."))
                    continue
                }
                if let variantKey = instRef.variant?.trimmingCharacters(in: .whitespacesAndNewlines), !variantKey.isEmpty {
                    if variantIndex[compKey]?.contains(variantKey) != true {
                        errors.append(diagnostic("graph.unknownVariant", "$.nodes[\(i)].instance.variant", "Instance '\(key)' references unknown variant '\(variantKey)' in component '\(compKey)'."))
                    }
                }
            }
        }

        // Check component reference cycles
        var compVisited = Set<String>()
        var compVisiting = Set<String>()
        for (i, comp) in ir.components.enumerated() {
            let cKey = comp.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if hasComponentCycle(
                componentKey: cKey,
                ir: ir,
                nodeIndex: nodeIndex,
                componentIndex: componentIndex,
                variantIndex: variantIndex,
                visiting: &compVisiting,
                visited: &compVisited
            ) {
                errors.append(diagnostic("graph.componentCycle", "$.components[\(i)]", "Component '\(cKey)' forms a reference cycle."))
            }
        }

        return errors
    }

    private static func diagnostic(_ code: String, _ path: String, _ message: String) -> DesignDecodeDiagnostic {
        DesignDecodeDiagnostic(code: code, severity: .error, path: path, message: message)
    }

    /// Traverse a node tree detecting cycles, unknown children, and multiple parents.
    private static func traverseNodeTree(
        key: String,
        rootOwner: String,
        ir: DesignIR,
        nodeIndex: [String: Int],
        ownerMap: inout [String: String],
        rootOwnerMap: inout [String: String],
        globalVisited: inout Set<String>,
        visiting: inout Set<String>,
        pathPrefix: String,
        errors: inout [DesignDecodeDiagnostic]
    ) {
        guard let idx = nodeIndex[key] else { return }
        if visiting.contains(key) {
            errors.append(diagnostic("graph.cycle", pathPrefix, "Cycle detected involving node '\(key)'."))
            return
        }
        if globalVisited.contains(key) {
            // Check cross-root ownership: if this node was reached from a different root
            if let existingRoot = rootOwnerMap[key], existingRoot != rootOwner {
                errors.append(diagnostic("graph.multipleParents", pathPrefix, "Node '\(key)' is claimed by both '\(existingRoot)' and '\(rootOwner)'."))
            }
            return
        }
        visiting.insert(key)
        globalVisited.insert(key)
        rootOwnerMap[key] = rootOwner
        let node = ir.nodes[idx]
        for childKey in node.children {
            let trimmedChild = childKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if nodeIndex[trimmedChild] == nil {
                errors.append(diagnostic("graph.unknownNode", "\(pathPrefix).nodes[\(idx)].children", "Child '\(trimmedChild)' of node '\(key)' does not match any node."))
                continue
            }
            if let existingOwner = ownerMap[trimmedChild], existingOwner != key {
                errors.append(diagnostic("graph.multipleParents", "\(pathPrefix).nodes[\(idx)].children", "Node '\(trimmedChild)' is claimed by both '\(existingOwner)' and '\(key)'."))
            } else {
                ownerMap[trimmedChild] = key
            }
            // Always recurse into children: visiting check at top catches back-edges as cycles,
            // globalVisited check at top skips already-processed nodes and checks cross-root ownership.
            traverseNodeTree(
                key: trimmedChild,
                rootOwner: rootOwner,
                ir: ir,
                nodeIndex: nodeIndex,
                ownerMap: &ownerMap,
                rootOwnerMap: &rootOwnerMap,
                globalVisited: &globalVisited,
                visiting: &visiting,
                pathPrefix: pathPrefix,
                errors: &errors
            )
        }
        visiting.remove(key)
    }

    /// Detect component reference cycles by walking instance references.
    private static func hasComponentCycle(
        componentKey: String,
        ir: DesignIR,
        nodeIndex: [String: Int],
        componentIndex: [String: Int],
        variantIndex: [String: Set<String>],
        visiting: inout Set<String>,
        visited: inout Set<String>
    ) -> Bool {
        if visited.contains(componentKey) { return false }
        if visiting.contains(componentKey) { return true }
        visiting.insert(componentKey)

        guard let compIdx = componentIndex[componentKey] else {
            visiting.remove(componentKey)
            visited.insert(componentKey)
            return false
        }

        let comp = ir.components[compIdx]
        let allRoots = [comp.root] + comp.variants.map(\.root)
        for rootKey in allRoots {
            let trimmedRoot = rootKey.trimmingCharacters(in: .whitespacesAndNewlines)
            var nodeVisited = Set<String>()
            if walkNodeForComponentCycle(
                nodeKey: trimmedRoot,
                ir: ir,
                nodeIndex: nodeIndex,
                componentIndex: componentIndex,
                variantIndex: variantIndex,
                componentVisiting: &visiting,
                componentVisited: &visited,
                nodeVisited: &nodeVisited
            ) {
                visiting.remove(componentKey)
                return true
            }
        }

        visiting.remove(componentKey)
        visited.insert(componentKey)
        return false
    }

    private static func walkNodeForComponentCycle(
        nodeKey: String,
        ir: DesignIR,
        nodeIndex: [String: Int],
        componentIndex: [String: Int],
        variantIndex: [String: Set<String>],
        componentVisiting: inout Set<String>,
        componentVisited: inout Set<String>,
        nodeVisited: inout Set<String>
    ) -> Bool {
        guard let idx = nodeIndex[nodeKey], !nodeVisited.contains(nodeKey) else { return false }
        nodeVisited.insert(nodeKey)
        let node = ir.nodes[idx]
        if node.kind == .instance, let instRef = node.instance {
            let refCompKey = instRef.component.trimmingCharacters(in: .whitespacesAndNewlines)
            if hasComponentCycle(
                componentKey: refCompKey,
                ir: ir,
                nodeIndex: nodeIndex,
                componentIndex: componentIndex,
                variantIndex: variantIndex,
                visiting: &componentVisiting,
                visited: &componentVisited
            ) {
                return true
            }
        }
        for childKey in node.children {
            let trimmedChild = childKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if walkNodeForComponentCycle(
                nodeKey: trimmedChild,
                ir: ir,
                nodeIndex: nodeIndex,
                componentIndex: componentIndex,
                variantIndex: variantIndex,
                componentVisiting: &componentVisiting,
                componentVisited: &componentVisited,
                nodeVisited: &nodeVisited
            ) {
                return true
            }
        }
        return false
    }

    // MARK: - Document compilation

    private struct CompiledDocument {
        let document: DesignDocument
        let diagnostics: [DesignDecodeDiagnostic]
        let nodeCount: Int
    }

    private enum CompileResult {
        case success(CompiledDocument)
        case failure([DesignDecodeDiagnostic])
    }

    private static func compileDocument(
        _ ir: DesignIR,
        existingWarnings: [DesignDecodeDiagnostic],
        existingInfos: [DesignDecodeDiagnostic]
    ) -> CompileResult {
        let diagnostics: [DesignDecodeDiagnostic] = existingWarnings + existingInfos
        var valueErrors: [DesignDecodeDiagnostic] = []
        var nodeCount = 0

        // Build node index
        var nodeIndex: [String: DesignIRNode] = [:]
        for node in ir.nodes {
            nodeIndex[node.key.trimmingCharacters(in: .whitespacesAndNewlines)] = node
        }

        // Build component index
        var componentDict: [String: DesignIRComponent] = [:]
        for comp in ir.components {
            componentDict[comp.key.trimmingCharacters(in: .whitespacesAndNewlines)] = comp
        }

        // Compile color tokens
        let compiledColorTokens = ir.colorTokens.map { token in
            let normalizedName = token.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return DesignToken(
                id: identifier(
                    pageID: ir.pageID,
                    category: "color-token",
                    key: token.key.trimmingCharacters(in: .whitespacesAndNewlines)
                ),
                name: normalizedName,
                color: token.color
            )
        }
        let colorTokenNamesByKey = Dictionary(
            uniqueKeysWithValues: ir.colorTokens.map {
                (
                    $0.key.trimmingCharacters(in: .whitespacesAndNewlines),
                    $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
        )

        // Compile number tokens
        let compiledNumberTokens = ir.numberTokens.map { token in
            let normalizedName = token.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return DesignNumberToken(
                id: identifier(
                    pageID: ir.pageID,
                    category: "number-token",
                    key: token.key.trimmingCharacters(in: .whitespacesAndNewlines)
                ),
                name: normalizedName,
                value: token.value
            )
        }
        let numberTokenNamesByKey = Dictionary(
            uniqueKeysWithValues: ir.numberTokens.map {
                (
                    $0.key.trimmingCharacters(in: .whitespacesAndNewlines),
                    $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
        )

        // Compile components
        var compiledComponents: [DesignComponent] = []
        for comp in ir.components {
            let compKey = comp.key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let rootIRNode = nodeIndex[comp.root.trimmingCharacters(in: .whitespacesAndNewlines)] else {
                valueErrors.append(diagnostic("graph.unknownNode", "$.components", "Component '\(compKey)' root '\(comp.root)' not found."))
                continue
            }
            let (rootNode, rootErrors) = compileNodeTree(
                rootIRNode,
                ir: ir,
                nodeIndex: nodeIndex,
                componentDict: componentDict,
                pageID: ir.pageID,
                colorTokenNamesByKey: colorTokenNamesByKey,
                numberTokenNamesByKey: numberTokenNamesByKey,
                nodeCount: &nodeCount
            )
            valueErrors.append(contentsOf: rootErrors)

            var compiledVariants: [DesignComponentVariant] = []
            for variant in comp.variants {
                let vKey = variant.key.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let variantRootIR = nodeIndex[variant.root.trimmingCharacters(in: .whitespacesAndNewlines)] else {
                    valueErrors.append(diagnostic("graph.unknownNode", "$.components[\(compKey)].variants", "Variant '\(vKey)' root '\(variant.root)' not found."))
                    continue
                }
                let (variantRoot, variantErrors) = compileNodeTree(
                    variantRootIR,
                    ir: ir,
                    nodeIndex: nodeIndex,
                    componentDict: componentDict,
                    pageID: ir.pageID,
                    colorTokenNamesByKey: colorTokenNamesByKey,
                    numberTokenNamesByKey: numberTokenNamesByKey,
                    nodeCount: &nodeCount
                )
                valueErrors.append(contentsOf: variantErrors)
                compiledVariants.append(DesignComponentVariant(
                    id: identifier(pageID: ir.pageID, category: "variant", key: "\(compKey):\(vKey)"),
                    name: variant.name,
                    root: variantRoot
                ))
            }

            compiledComponents.append(DesignComponent(
                id: identifier(pageID: ir.pageID, category: "component", key: compKey),
                name: comp.name,
                root: rootNode,
                variants: compiledVariants
            ))
        }

        // Compile document root
        let rootKey = ir.root.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let rootIRNode = nodeIndex[rootKey] else {
            return .failure([diagnostic("graph.unknownRoot", "$.root", "Root '\(rootKey)' not found.")])
        }
        let (rootNode, rootErrors) = compileNodeTree(
            rootIRNode,
            ir: ir,
            nodeIndex: nodeIndex,
            componentDict: componentDict,
            pageID: ir.pageID,
            colorTokenNamesByKey: colorTokenNamesByKey,
            numberTokenNamesByKey: numberTokenNamesByKey,
            nodeCount: &nodeCount
        )
        valueErrors.append(contentsOf: rootErrors)

        if !valueErrors.isEmpty {
            return .failure(valueErrors.sorted { ($0.path, $0.code) < ($1.path, $1.code) })
        }

        let document = DesignDocument(
            schemaVersion: DesignDocument.currentSchemaVersion,
            id: identifier(pageID: ir.pageID, category: "document", key: ir.name),
            pageID: ir.pageID,
            name: ir.name,
            tokens: compiledColorTokens,
            numberTokens: compiledNumberTokens,
            components: compiledComponents,
            root: rootNode
        )

        let changeSet = DesignChangeSet(pageID: ir.pageID, document: document)
        switch DesignChangeSetValidator.validate(changeSet, selectedPageID: ir.pageID) {
        case .success:
            break
        case .failure(let validationError):
            return .failure([diagnostic("domain.validation", "$", "Validation failed: \(validationError)")])
        }

        return .success(CompiledDocument(document: document, diagnostics: diagnostics, nodeCount: nodeCount))
    }

    // MARK: - Node compilation

    private static func compileNodeTree(
        _ irNode: DesignIRNode,
        ir: DesignIR,
        nodeIndex: [String: DesignIRNode],
        componentDict: [String: DesignIRComponent],
        pageID: UUID,
        colorTokenNamesByKey: [String: String],
        numberTokenNamesByKey: [String: String],
        nodeCount: inout Int,
        visitingKeys: Set<String> = []
    ) -> (DesignNode, [DesignDecodeDiagnostic]) {
        nodeCount += 1
        var errors: [DesignDecodeDiagnostic] = []
        let key = irNode.key.trimmingCharacters(in: .whitespacesAndNewlines)

        // Value validation
        if irNode.layout.width < 0 {
            errors.append(diagnostic("value.negativeSize", "$.nodes[\(key)].layout.width", "Width must not be negative."))
        }
        if irNode.layout.height < 0 {
            errors.append(diagnostic("value.negativeSize", "$.nodes[\(key)].layout.height", "Height must not be negative."))
        }
        if !irNode.layout.x.isFinite || !irNode.layout.y.isFinite
            || !irNode.layout.width.isFinite || !irNode.layout.height.isFinite {
            errors.append(diagnostic("value.nonFinite", "$.nodes[\(key)].layout", "Layout values must be finite."))
        }
        if let opacity = irNode.style?.opacity, !(0...1).contains(opacity) {
            errors.append(diagnostic("value.invalidOpacity", "$.nodes[\(key)].style.opacity", "Opacity must be between 0 and 1."))
        }
        if let strokeWidth = irNode.style?.strokeWidth, strokeWidth < 0 {
            errors.append(diagnostic("value.invalidStroke", "$.nodes[\(key)].style.strokeWidth", "Stroke width must not be negative."))
        }
        if let cornerRadius = irNode.style?.cornerRadius, cornerRadius < 0 {
            errors.append(diagnostic("value.invalidCornerRadius", "$.nodes[\(key)].style.cornerRadius", "Corner radius must not be negative."))
        }
        if irNode.kind == .text {
            let textContent = irNode.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if textContent.isEmpty {
                errors.append(diagnostic("value.missingText", "$.nodes[\(key)]", "Text node '\(key)' must have non-empty text."))
            }
        }
        if irNode.kind != .instance && irNode.instance != nil {
            errors.append(diagnostic("value.invalidInstancePayload", "$.nodes[\(key)]", "Non-instance node '\(key)' must not carry an instance reference."))
        }

        // IR references use keys; persisted DesignDocument references use token names.
        let xToken = persistedTokenReference(
            irNode.numberBindings?.x,
            tokenNamesByKey: numberTokenNamesByKey
        )
        let yToken = persistedTokenReference(
            irNode.numberBindings?.y,
            tokenNamesByKey: numberTokenNamesByKey
        )
        let widthToken = persistedTokenReference(
            irNode.numberBindings?.width,
            tokenNamesByKey: numberTokenNamesByKey
        )
        let heightToken = persistedTokenReference(
            irNode.numberBindings?.height,
            tokenNamesByKey: numberTokenNamesByKey
        )
        let fontSizeToken = persistedTokenReference(
            irNode.numberBindings?.fontSize,
            tokenNamesByKey: numberTokenNamesByKey
        )
        let cornerRadiusToken = persistedTokenReference(
            irNode.numberBindings?.cornerRadius,
            tokenNamesByKey: numberTokenNamesByKey
        )

        // Map kind
        let nodeType: DesignNodeType
        switch irNode.kind {
        case .frame: nodeType = .frame
        case .text: nodeType = .text
        case .rect: nodeType = .rect
        case .instance: nodeType = .instance
        }

        // Instance component/variant IDs
        var componentID: UUID? = nil
        var variantID: UUID? = nil
        if irNode.kind == .instance, let instRef = irNode.instance {
            let compKey = instRef.component.trimmingCharacters(in: .whitespacesAndNewlines)
            componentID = identifier(pageID: pageID, category: "component", key: compKey)
            if let variantKey = instRef.variant?.trimmingCharacters(in: .whitespacesAndNewlines), !variantKey.isEmpty {
                variantID = identifier(pageID: pageID, category: "variant", key: "\(compKey):\(variantKey)")
            }
        }

        // Map responsive overrides
        var responsive: DesignResponsiveOverrides? = nil
        if let irResponsive = irNode.responsive {
            responsive = DesignResponsiveOverrides(
                phone: irResponsive.compact.map { DesignLayoutOverride(x: $0.x, y: $0.y, width: $0.width, height: $0.height) },
                tablet: irResponsive.regular.map { DesignLayoutOverride(x: $0.x, y: $0.y, width: $0.width, height: $0.height) },
                desktop: nil
            )
        }

        // Compile children (graph validation guarantees no cycles, but guard defensively)
        var compiledChildren: [DesignNode] = []
        var nextVisiting = visitingKeys
        nextVisiting.insert(key)
        for childKey in irNode.children {
            let trimmedChild = childKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if nextVisiting.contains(trimmedChild) { continue }
            if let childIR = nodeIndex[trimmedChild] {
                let (childNode, childErrors) = compileNodeTree(
                    childIR,
                    ir: ir,
                    nodeIndex: nodeIndex,
                    componentDict: componentDict,
                    pageID: pageID,
                    colorTokenNamesByKey: colorTokenNamesByKey,
                    numberTokenNamesByKey: numberTokenNamesByKey,
                    nodeCount: &nodeCount,
                    visitingKeys: nextVisiting
                )
                errors.append(contentsOf: childErrors)
                compiledChildren.append(childNode)
            }
        }

        let node = DesignNode(
            id: identifier(pageID: pageID, category: "node", key: key),
            type: nodeType,
            name: irNode.name,
            x: irNode.layout.x,
            y: irNode.layout.y,
            width: irNode.layout.width,
            height: irNode.layout.height,
            text: irNode.text,
            fontSize: irNode.typography?.fontSize,
            fontWeight: irNode.typography?.fontWeight,
            textAlign: irNode.typography?.textAlign,
            fontFamily: irNode.typography?.fontFamily,
            fill: persistedColorReference(
                irNode.style?.fill,
                tokenNamesByKey: colorTokenNamesByKey
            ),
            hoverFill: persistedColorReference(
                irNode.style?.hoverFill,
                tokenNamesByKey: colorTokenNamesByKey
            ),
            pressFill: persistedColorReference(
                irNode.style?.pressFill,
                tokenNamesByKey: colorTokenNamesByKey
            ),
            transitionMs: irNode.style?.transitionMs,
            opacity: irNode.style?.opacity,
            stroke: persistedColorReference(
                irNode.style?.stroke,
                tokenNamesByKey: colorTokenNamesByKey
            ),
            strokeWidth: irNode.style?.strokeWidth,
            cornerRadius: irNode.style?.cornerRadius,
            linkURL: irNode.interaction?.linkURL,
            linkPageID: irNode.interaction?.linkPageID,
            componentID: componentID,
            variantID: variantID,
            xToken: xToken,
            yToken: yToken,
            widthToken: widthToken,
            heightToken: heightToken,
            fontSizeToken: fontSizeToken,
            cornerRadiusToken: cornerRadiusToken,
            responsive: responsive,
            children: compiledChildren
        )

        return (node, errors)
    }

    private static func tokenReferenceKey(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value.hasPrefix("$") ? String(value.dropFirst()) : value
    }

    private static func tokenNameNormalizationDiagnostics(
        for ir: DesignIR
    ) -> [DesignDecodeDiagnostic] {
        var diagnostics: [DesignDecodeDiagnostic] = []

        for (index, token) in ir.colorTokens.enumerated() {
            appendTokenNameNormalization(
                token.name,
                path: "$.colorTokens[\(index)].name",
                to: &diagnostics
            )
        }
        for (index, token) in ir.numberTokens.enumerated() {
            appendTokenNameNormalization(
                token.name,
                path: "$.numberTokens[\(index)].name",
                to: &diagnostics
            )
        }
        return diagnostics
    }

    private static func appendTokenNameNormalization(
        _ name: String,
        path: String,
        to diagnostics: inout [DesignDecodeDiagnostic]
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != name else { return }
        diagnostics.append(DesignDecodeDiagnostic(
            code: "normalize.trimmedWhitespace",
            severity: .info,
            path: path,
            message: "Removed surrounding whitespace.",
            before: name,
            after: trimmed
        ))
    }

    private static func colorTokenReferenceKey(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              value.hasPrefix("$"),
              value.count > 1
        else { return nil }
        return String(value.dropFirst())
    }

    private static func persistedTokenReference(
        _ value: String?,
        tokenNamesByKey: [String: String]
    ) -> String? {
        guard let key = tokenReferenceKey(value),
              let name = tokenNamesByKey[key]
        else { return nil }
        return "$\(name)"
    }

    private static func persistedColorReference(
        _ value: String?,
        tokenNamesByKey: [String: String]
    ) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty
        else { return nil }
        guard let key = colorTokenReferenceKey(value),
              let name = tokenNamesByKey[key]
        else { return value }
        return "$\(name)"
    }
}
