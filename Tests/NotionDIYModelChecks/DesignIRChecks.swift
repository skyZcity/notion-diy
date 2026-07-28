import Foundation
import NotionDIYCore

func runDesignIRChecks() throws {
    try checkRejectedOutcomeHasNoChangeSet()
    try checkTruncatedDesignJSONIsRejected()
    try checkStrictDesignIRDecodes()
    try checkDesignIRRejectsUnknownTopLevelField()
    try checkDesignIRRejectsUnknownNodeKind()
    try checkDesignIRRejectsTopLevelTypeMismatch()
    try checkDesignIRRejectsNodeFieldTypeMismatch()
    try checkDesignIRRejectsNestedObjectTypeMismatch()
    try checkDesignIRRejectsArrayTypeMismatch()
    try checkDesignIRRejectsVersionTypeMismatch()
    try checkDesignIRRejectsKindTypeMismatch()
    try checkDesignIRDeterministicDiagnosticOrdering()
    try checkDesignIRRejectsResponsiveWrongType()
    try checkDesignIRRejectsMixedNodeArray()
    try checkDesignIRRejectsMixedChildrenArray()
    try checkDesignIRRejectsMixedColorTokenArray()
    try checkDesignIRRejectsMixedNumberTokenArray()
    try checkDesignIRRejectsMixedComponentArray()
    try checkDesignIRRejectsMixedVariantArray()
    try checkDesignIRRejectsNonIntegralVersion()
    try checkDesignIRRejectsInvalidPageUUIDWithDiagnostic()
    try checkDesignIRRejectsInvalidLinkPageUUIDWithDiagnostic()
    try checkDesignIRRejectsResponsiveScalarWithDiagnostic()
    try checkDesignIRRejectsNonFiniteNumericString()
    try checkLegacyDesignRejectsNonFiniteNumericString()
    try checkDesignIRPreservesNormalizationWithTypedFailure()
    // Task 3: compiler checks
    try checkCompilerStrictOutcome()
    try checkCompilerDeterministicIDs()
    try checkCompilerResolvesNumberTokenBindingByKey()
    try checkCompilerResolvesColorTokenReferenceByKey()
    try checkCompilerNormalizesTokenNameWhitespace()
    try checkCompilerRejectsDuplicateNumberTokenKey()
    try checkCompilerRejectsDuplicateColorTokenKeyAfterTrimming()
    try checkCompilerRejectsUnknownNumberTokenBinding()
    try checkCompilerRejectsUnknownColorTokenReference()
    try checkCompilerRejectedOutcomePreservesNormalizationDiagnostics()
    // Task 3: graph validation checks
    try checkCompilerRejectsDuplicateKey()
    try checkCompilerRejectsUnknownRoot()
    try checkCompilerRejectsRootNotFrame()
    try checkCompilerRejectsUnknownNode()
    try checkCompilerRejectsMultipleParents()
    try checkCompilerRejectsCycle()
    try checkCompilerRejectsOrphanNode()
    try checkCompilerRejectsInstanceReferenceMissing()
    try checkCompilerRejectsUnknownComponent()
    try checkCompilerRejectsUnknownVariant()
    try checkCompilerRejectsComponentCycle()
    // Task 3: value validation checks
    try checkCompilerRejectsNegativeWidth()
    try checkCompilerRejectsNegativeHeight()
    try checkCompilerRejectsNonFiniteLayout()
    try checkCompilerRejectsInvalidOpacity()
    try checkCompilerRejectsNegativeStrokeWidth()
    try checkCompilerRejectsNegativeCornerRadius()
    try checkCompilerRejectsMissingText()
    try checkCompilerRejectsInvalidInstancePayload()
    // Task 3: diagnostics/disposition/metrics checks
    try checkCompilerPreservesPassedDiagnostics()
    try checkCompilerSortedDiagnostics()
    try checkCompilerNormalizedDisposition()
    try checkCompilerRecoveredDisposition()
    try checkCompilerRejectsPassedError()
    // Task 3: cross-root ownership check
    try checkCompilerRejectsCrossRootOwnership()
    // Task 4: four-state disposition checks
    try checkStrictIRFixtureDisposition()
    try checkTrailingCommaDisposition()
    try checkNormalizedIRFixtureDisposition()
    try checkStrictLegacyObjectDisposition()
    try checkNestedDocumentStringDisposition()
    try checkTruncatedIRFixtureDisposition()
    try checkInvalidJSONDisposition()
    try checkLegacyNonUUIDDisposition()
    try checkLegacyDuplicateIDDisposition()
    try checkLegacyCornerRadiusArrayDisposition()
    // Task 4: review finding 1 — document metadata IDs don't pollute content pool
    try checkLegacyDocumentIDEqualsPageIDNotDuplicate()
    // Task 4: review finding 2 — responsive + numberToken normalization (strengthened)
    try checkIRResponsiveNumericStringNormalization()
    try checkIRNumberTokenNumericStringNormalization()
    try checkLegacyResponsiveNumericStringNormalization()
    try checkLegacyNumberTokenNumericStringNormalization()
    // Task 4: review finding 3 — per-corner radii rejection (strengthened)
    try checkLegacyPerCornerRadiiRejected()
    // Task 4: review finding 4 — source-identifiable malformed JSON (strengthened + adversarial)
    try checkMalformedJSONSourceClassification()
    try checkMalformedJSONKeysInsideStringsNotClassified()
    try checkAdversarialTopLevelValueNotClassified()
    try checkAdversarialNestedDocumentNotClassified()
    try checkAdversarialEscapedKeyNotClassified()
    try checkAdversarialDamagedSuffixBracesNotClassified()
    try checkMalformedLegacySourceRetained()
    try checkMalformedIRSourceRetained()
    // Task 4: outcome policy checks
    try checkStrictOutcomeCanApply()
    try checkNormalizedOutcomeCanApply()
    try checkRecoveredOutcomeCanApply()
    try checkRejectedOutcomeCannotApply()
    // Task 7: domain action policy checks
    try checkStrictProposalActions()
    try checkNormalizedProposalActions()
    try checkRecoveredProposalActions()
    try checkRejectedProposalActions()
}

private func checkRejectedOutcomeHasNoChangeSet() throws {
    let outcome = DesignDecodeOutcome.rejected(
        source: .unknown,
        diagnostics: [
            DesignDecodeDiagnostic(
                code: "json.truncated",
                severity: .error,
                path: "$",
                message: "The JSON input is truncated."
            )
        ]
    )
    try check(outcome.disposition == .rejected, "Rejected outcome should report rejected")
    try check(outcome.changeSet == nil, "Rejected outcome must not contain a change set")
    try check(outcome.metrics.errorCount == 1, "Rejected outcome should count errors")
}

private func checkTruncatedDesignJSONIsRejected() throws {
    let outcome = DesignChangeSetDecoding.decodeOutcome(
        fromArgumentsJSON: #"{"version":1,"pageID":"00000000-0000-0000-0000-00000000d201""#
    )
    try check(outcome.disposition == .rejected, "Truncated design JSON must be rejected")
    try check(
        outcome.diagnostics.contains { $0.code == "json.truncated" },
        "Truncated input should expose json.truncated"
    )
}

private func checkStrictDesignIRDecodes() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/design-ir-strict.json")
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let data = json.data(using: .utf8)!
    let ir = try JSONDecoder().decode(DesignIR.self, from: data)
    try check(ir.version == 1, "IR version should be 1")
    try check(ir.pageID == UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!, "IR pageID should decode")
    try check(ir.name == "Landing", "IR name should decode")
    try check(ir.viewport.width == 390, "Viewport width should decode")
    try check(ir.viewport.height == 844, "Viewport height should decode")
    try check(ir.root == "screen", "Root key should decode")
    try check(ir.nodes.count == 2, "Should have two nodes")
    try check(ir.nodes[0].key == "screen", "First node key should be screen")
    try check(ir.nodes[0].kind == .frame, "First node kind should be frame")
    try check(ir.nodes[0].style?.fill == "#F5F5F7", "Screen fill should decode")
    try check(ir.nodes[0].children == ["title"], "Screen children should decode")
    try check(ir.nodes[1].key == "title", "Second node key should be title")
    try check(ir.nodes[1].kind == .text, "Second node kind should be text")
    try check(ir.nodes[1].text == "Hello", "Title text should decode")
    try check(ir.colorTokens.isEmpty, "Absent colorTokens should default to []")
    try check(ir.numberTokens.isEmpty, "Absent numberTokens should default to []")
    try check(ir.components.isEmpty, "Absent components should default to []")

    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(diagnostics.isEmpty, "Strict fixture should pass validation with no diagnostics")
}

private func checkDesignIRRejectsUnknownTopLevelField() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [],
      "unknownField": true
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(diagnostics.contains { $0.code == "schema.unknownField" && $0.path == "$.unknownField" }, "Should report unknown top-level field")
}

private func checkDesignIRRejectsUnknownNodeKind() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": "screen", "kind": "circle", "layout": { "x": 0, "y": 0, "width": 100, "height": 100 } }
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(diagnostics.contains { $0.code == "schema.unknownKind" && $0.path == "$.nodes[0].kind" }, "Should report unknown node kind")
}

private func checkDesignIRRejectsTopLevelTypeMismatch() throws {
    let json = """
    {
      "version": "1",
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": []
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.version" },
        "Should report type mismatch for version as string"
    )
}

private func checkDesignIRRejectsNodeFieldTypeMismatch() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": 42, "kind": "frame", "layout": { "x": 0, "y": 0, "width": 100, "height": 100 } }
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes[0].key" },
        "Should report type mismatch for node key as number"
    )
}

private func checkDesignIRRejectsNestedObjectTypeMismatch() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        {
          "key": "n1",
          "kind": "frame",
          "layout": { "x": 0, "y": 0, "width": "100", "height": 100 }
        }
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes[0].layout.width" },
        "Should report type mismatch for layout.width as string"
    )
}

private func checkDesignIRRejectsArrayTypeMismatch() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": "not-an-array"
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes" },
        "Should report type mismatch for nodes as string"
    )
}

private func checkDesignIRRejectsVersionTypeMismatch() throws {
    // version as string "1" should get typeMismatch, not unsupportedVersion
    let json = """
    {
      "version": "1",
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": []
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.version" },
        "String version should get typeMismatch"
    )
    try check(
        !diagnostics.contains { $0.code == "schema.unsupportedVersion" },
        "String version should NOT get unsupportedVersion"
    )

    // version as integer 2 should get unsupportedVersion
    let json2 = """
    {
      "version": 2,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": []
    }
    """
    let data2 = json2.data(using: .utf8)!
    let diagnostics2 = DesignIRSchema.validateJSONObject(data2)
    try check(
        diagnostics2.contains { $0.code == "schema.unsupportedVersion" && $0.path == "$.version" },
        "Integer version 2 should get unsupportedVersion"
    )
    try check(
        !diagnostics2.contains { $0.code == "schema.typeMismatch" },
        "Integer version 2 should NOT get typeMismatch"
    )
}

private func checkDesignIRRejectsKindTypeMismatch() throws {
    // kind as number should get typeMismatch, not unknownKind
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": "n1", "kind": 123, "layout": { "x": 0, "y": 0, "width": 100, "height": 100 } }
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes[0].kind" },
        "Number kind should get typeMismatch"
    )
    try check(
        !diagnostics.contains { $0.code == "schema.unknownKind" && $0.path == "$.nodes[0].kind" },
        "Number kind should NOT get unknownKind"
    )

    // kind as string "circle" should get unknownKind
    let json2 = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": "n1", "kind": "circle", "layout": { "x": 0, "y": 0, "width": 100, "height": 100 } }
      ]
    }
    """
    let data2 = json2.data(using: .utf8)!
    let diagnostics2 = DesignIRSchema.validateJSONObject(data2)
    try check(
        diagnostics2.contains { $0.code == "schema.unknownKind" && $0.path == "$.nodes[0].kind" },
        "Unknown string kind should get unknownKind"
    )
    try check(
        !diagnostics2.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes[0].kind" },
        "Unknown string kind should NOT get typeMismatch"
    )
}

private func checkDesignIRDeterministicDiagnosticOrdering() throws {
    let json = """
    {
      "version": "1",
      "name": 42,
      "viewport": { "width": "390", "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": 1, "kind": 2, "layout": { "x": "0", "y": 0, "width": 100, "height": 100 } }
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(diagnostics.count >= 5, "Should have multiple diagnostics")

    // Verify paths are in sorted order
    for i in 1..<diagnostics.count {
        try check(
            diagnostics[i - 1].path <= diagnostics[i].path,
            "Diagnostics should be sorted by path: \(diagnostics[i - 1].path) <= \(diagnostics[i].path)"
        )
    }
}

private func checkDesignIRRejectsResponsiveWrongType() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": "n1", "kind": "frame", "layout": { "x": 0, "y": 0, "width": 100, "height": 100 }, "responsive": "bad" }
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes[0].responsive" },
        "Should report type mismatch for responsive as string"
    )
}

private func checkDesignIRRejectsMixedNodeArray() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": "n1", "kind": "frame", "layout": { "x": 0, "y": 0, "width": 100, "height": 100 } },
        "bad-item"
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes[1]" },
        "Should report type mismatch for non-object in nodes array at index 1"
    )
}

private func checkDesignIRRejectsMixedChildrenArray() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        { "key": "n1", "kind": "frame", "layout": { "x": 0, "y": 0, "width": 100, "height": 100 }, "children": ["ok", 42] }
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.nodes[0].children[1]" },
        "Should report type mismatch for non-string in children at index 1"
    )
}

private func checkDesignIRRejectsMixedColorTokenArray() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [],
      "colorTokens": [
        { "key": "bg", "name": "background", "color": "#FFF" },
        42
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.colorTokens[1]" },
        "Should report type mismatch for non-object in colorTokens at index 1"
    )
}

private func checkDesignIRRejectsMixedNumberTokenArray() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [],
      "numberTokens": [
        { "key": "sm", "name": "space.sm", "value": 8 },
        "bad"
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.numberTokens[1]" },
        "Should report type mismatch for non-object in numberTokens at index 1"
    )
}

private func checkDesignIRRejectsMixedComponentArray() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [],
      "components": [
        { "key": "btn", "name": "Button", "root": "btn-root" },
        true
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.components[1]" },
        "Should report type mismatch for non-object in components at index 1"
    )
}

private func checkDesignIRRejectsMixedVariantArray() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [],
      "components": [
        { "key": "btn", "name": "Button", "root": "btn-root", "variants": [
          { "key": "v1", "name": "Primary", "root": "v1-root" },
          99
        ]}
      ]
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.components[0].variants[1]" },
        "Should report type mismatch for non-object in variants at index 1"
    )
}

private func checkDesignIRRejectsNonIntegralVersion() throws {
    // version 1.5 should get typeMismatch (not integer)
    let json = """
    {
      "version": 1.5,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Test",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": []
    }
    """
    let data = json.data(using: .utf8)!
    let diagnostics = DesignIRSchema.validateJSONObject(data)
    try check(
        diagnostics.contains { $0.code == "schema.typeMismatch" && $0.path == "$.version" },
        "Non-integral version 1.5 should get typeMismatch"
    )
    try check(
        !diagnostics.contains { $0.code == "schema.unsupportedVersion" },
        "Non-integral version 1.5 should NOT get unsupportedVersion"
    )
}

private func checkDesignIRRejectsInvalidPageUUIDWithDiagnostic() throws {
    let json = """
    {
      "version": 1,
      "pageID": "not-a-uuid",
      "name": "Invalid page",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        {
          "key": "screen",
          "kind": "frame",
          "layout": { "x": 0, "y": 0, "width": 390, "height": 844 }
        }
      ]
    }
    """

    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Invalid IR pageID should be rejected")
    try check(
        outcome.diagnostics.contains {
            $0.code == "schema.decodeFailure"
                && $0.severity == .error
                && $0.path == "$.pageID"
        },
        "Invalid IR pageID should produce a path-bearing decode diagnostic"
    )
    try check(outcome.metrics.errorCount >= 1, "Invalid IR pageID should increment errorCount")
}

private func checkDesignIRRejectsInvalidLinkPageUUIDWithDiagnostic() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Invalid link",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        {
          "key": "screen",
          "kind": "frame",
          "layout": { "x": 0, "y": 0, "width": 390, "height": 844 },
          "interaction": { "linkPageID": "not-a-uuid" }
        }
      ]
    }
    """

    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Invalid IR linkPageID should be rejected")
    try check(
        outcome.diagnostics.contains {
            $0.code == "schema.decodeFailure"
                && $0.severity == .error
                && $0.path == "$.nodes[0].interaction.linkPageID"
        },
        "Invalid IR linkPageID should produce a nested path-bearing diagnostic"
    )
    try check(outcome.metrics.errorCount >= 1, "Invalid IR linkPageID should increment errorCount")
}

private func checkDesignIRRejectsResponsiveScalarWithDiagnostic() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Invalid responsive",
      "viewport": { "width": 390, "height": 844 },
      "root": "screen",
      "nodes": [
        {
          "key": "screen",
          "kind": "frame",
          "layout": { "x": 0, "y": 0, "width": 390, "height": 844 },
          "responsive": { "compact": "bad" }
        }
      ]
    }
    """

    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Scalar responsive override should be rejected")
    try check(
        outcome.diagnostics.contains {
            $0.code == "schema.decodeFailure"
                && $0.severity == .error
                && $0.path == "$.nodes[0].responsive.compact"
        },
        "Scalar responsive override should produce a nested path-bearing diagnostic"
    )
    try check(
        outcome.metrics.errorCount >= 1,
        "Scalar responsive override should increment errorCount"
    )
}

private func checkDesignIRRejectsNonFiniteNumericString() throws {
    for value in ["nan", "inf", "-inf", "1e309"] {
        let json = """
        {
          "version": 1,
          "pageID": "00000000-0000-0000-0000-00000000D201",
          "name": "Invalid number",
          "viewport": { "width": 390, "height": 844 },
          "root": "screen",
          "nodes": [
            {
              "key": "screen",
              "kind": "frame",
              "layout": { "x": 0, "y": 0, "width": "\(value)", "height": 844 }
            }
          ]
        }
        """

        let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
        try check(
            outcome.disposition == .rejected,
            "Non-finite numeric string \(value) should be rejected without crashing"
        )
        try check(
            outcome.metrics.errorCount >= 1,
            "Non-finite numeric string \(value) should produce an error diagnostic"
        )
    }
}

private func checkLegacyDesignRejectsNonFiniteNumericString() throws {
    let fixture = try loadFixture("design-legacy-nested-document.json")
    let json = fixture.replacingOccurrences(
        of: "\\\"width\\\":390",
        with: "\\\"width\\\":\\\"1e309\\\""
    )
    try check(json != fixture, "Legacy non-finite fixture mutation should apply")

    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(
        outcome.disposition == .rejected,
        "Legacy non-finite numeric string should reject without crashing"
    )
    try check(
        outcome.metrics.errorCount >= 1,
        "Legacy non-finite numeric string should produce an error diagnostic"
    )
}

private func checkDesignIRPreservesNormalizationWithTypedFailure() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Normalized then rejected",
      "viewport": { "width": "390", "height": 844 },
      "root": "screen",
      "nodes": [
        {
          "key": "screen",
          "kind": "frame",
          "layout": { "x": 0, "y": 0, "width": 390, "height": 844 },
          "interaction": { "linkPageID": "not-a-uuid" }
        }
      ]
    }
    """

    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Typed failure after normalization should reject")
    try check(
        outcome.diagnostics.contains {
            $0.code == "normalize.numberString" && $0.path == "$.viewport.width"
        },
        "Normalization diagnostic should be preserved before typed failure"
    )
    try check(
        outcome.diagnostics.contains {
            $0.code == "schema.decodeFailure"
                && $0.path == "$.nodes[0].interaction.linkPageID"
        },
        "Typed failure path should survive the normalized decode branch"
    )
    try check(outcome.metrics.normalizationCount == 1, "Normalization count should be preserved")
    try check(outcome.metrics.errorCount == 1, "Typed failure should count as one error")
}

// MARK: - Task 3: Compiler checks

private func loadStrictIR() throws -> DesignIR {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/design-ir-strict.json")
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let data = json.data(using: .utf8)!
    return try JSONDecoder().decode(DesignIR.self, from: data)
}

private func checkCompilerStrictOutcome() throws {
    let ir = try loadStrictIR()
    let outcome = DesignIRCompiler.compile(ir)
    try check(outcome.source == .designIR, "Compiled IR should report designIR source")
    try check(outcome.disposition == .strict, "Strict IR should remain strict")
    guard let changeSet = outcome.changeSet else {
        throw CheckFailure(description: "Strict IR should compile")
    }
    try check(changeSet.document.root.type == .frame, "IR root should compile as frame")
    try check(changeSet.document.root.children.first?.text == "Hello", "Text should be preserved")
    try check(changeSet.document.schemaVersion == 12, "Compiler should emit schema 12")
}

private func checkCompilerDeterministicIDs() throws {
    let ir = try loadStrictIR()
    let outcome1 = DesignIRCompiler.compile(ir)
    let outcome2 = DesignIRCompiler.compile(ir)
    guard let cs1 = outcome1.changeSet, let cs2 = outcome2.changeSet else {
        throw CheckFailure(description: "Both compiles should succeed")
    }
    try check(cs1.document.id == cs2.document.id, "Document IDs must be deterministic")
    try check(
        cs1.document.root.id == cs2.document.root.id,
        "Root node IDs must be deterministic"
    )
    try check(
        cs1.document.root.children.first?.id == cs2.document.root.children.first?.id,
        "Child node IDs must be deterministic"
    )
}

private func checkCompilerResolvesNumberTokenBindingByKey() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Token binding",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844),
                numberBindings: DesignIRNumberBindings(width: "space-sm")
            )
        ],
        numberTokens: [
            DesignIRNumberToken(key: "space-sm", name: "space.sm", value: 8)
        ]
    )

    let outcome = DesignIRCompiler.compile(ir)
    guard let document = outcome.changeSet?.document else {
        throw CheckFailure(description: "Number token binding by key should compile")
    }
    try check(
        document.root.widthToken == "$space.sm",
        "Compiled number binding should persist the resolver token name"
    )
    try check(
        DesignTokenResolver.resolvedDocument(document).root.width == 8,
        "Number token key should resolve to the token value when key and name differ"
    )
}

private func checkCompilerResolvesColorTokenReferenceByKey() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Color token",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844),
                style: DesignIRStyle(fill: "$surface")
            )
        ],
        colorTokens: [
            DesignIRColorToken(key: "surface", name: "color.surface", color: "#112233")
        ]
    )

    let outcome = DesignIRCompiler.compile(ir)
    guard let document = outcome.changeSet?.document else {
        throw CheckFailure(description: "Color token reference by key should compile")
    }
    try check(
        document.root.fill == "$color.surface",
        "Compiled color reference should persist the resolver token name"
    )
    try check(
        DesignTokenResolver.resolvedDocument(document).root.fill == "#112233",
        "Color token key should resolve to the token color when key and name differ"
    )
}

private func checkCompilerNormalizesTokenNameWhitespace() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Trimmed token names",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844),
                style: DesignIRStyle(fill: "$surface"),
                numberBindings: DesignIRNumberBindings(width: "space")
            )
        ],
        colorTokens: [
            DesignIRColorToken(key: "surface", name: "color.surface ", color: "#112233")
        ],
        numberTokens: [
            DesignIRNumberToken(key: "space", name: " space.md", value: 16)
        ]
    )

    let outcome = DesignIRCompiler.compile(ir)
    try check(
        outcome.disposition == .normalized,
        "Token-name whitespace should be reported as normalization"
    )
    try check(
        outcome.diagnostics.filter { $0.code == "normalize.trimmedWhitespace" }.count == 2,
        "Both token names should report whitespace normalization"
    )
    guard let document = outcome.changeSet?.document else {
        throw CheckFailure(description: "Trimmed token names should compile")
    }
    try check(document.root.fill == "$color.surface", "Color reference should use trimmed name")
    try check(document.root.widthToken == "$space.md", "Number reference should use trimmed name")
    let resolved = DesignTokenResolver.resolvedDocument(document)
    try check(resolved.root.fill == "#112233", "Trimmed color token should resolve")
    try check(resolved.root.width == 16, "Trimmed number token should resolve")
}

private func checkCompilerRejectsDuplicateNumberTokenKey() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Duplicate tokens",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844)
            )
        ],
        numberTokens: [
            DesignIRNumberToken(key: "space", name: "space.sm", value: 8),
            DesignIRNumberToken(key: "space", name: "space.lg", value: 24)
        ]
    )

    try assertRejected(
        DesignIRCompiler.compile(ir),
        code: "graph.duplicateKey",
        label: "Duplicate number token key"
    )
}

private func checkCompilerRejectsDuplicateColorTokenKeyAfterTrimming() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Duplicate color tokens",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844)
            )
        ],
        colorTokens: [
            DesignIRColorToken(key: "surface", name: "color.surface", color: "#112233"),
            DesignIRColorToken(key: " surface ", name: "color.surface.alt", color: "#445566"),
        ]
    )

    try assertRejected(
        DesignIRCompiler.compile(ir),
        code: "graph.duplicateKey",
        label: "Duplicate trimmed color token key"
    )
}

private func checkCompilerRejectsUnknownNumberTokenBinding() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Unknown number token",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844),
                numberBindings: DesignIRNumberBindings(width: "missing")
            )
        ]
    )

    try assertRejected(
        DesignIRCompiler.compile(ir),
        code: "graph.unknownNumberToken",
        label: "Unknown number token binding"
    )
}

private func checkCompilerRejectsUnknownColorTokenReference() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Unknown color token",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844),
                style: DesignIRStyle(fill: "$missing")
            )
        ]
    )

    try assertRejected(
        DesignIRCompiler.compile(ir),
        code: "graph.unknownColorToken",
        label: "Unknown color token reference"
    )
}

private func checkCompilerRejectedOutcomePreservesNormalizationDiagnostics() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Rejected normalization",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "screen",
        nodes: [
            DesignIRNode(
                key: "screen",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: 390, height: 844),
                numberBindings: DesignIRNumberBindings(width: "missing")
            )
        ],
        numberTokens: [
            DesignIRNumberToken(key: "space", name: " space.md ", value: 16)
        ]
    )

    let outcome = DesignIRCompiler.compile(ir)
    try check(outcome.disposition == .rejected, "Unknown token binding should reject")
    try check(
        outcome.diagnostics.contains {
            $0.code == "normalize.trimmedWhitespace"
                && $0.path == "$.numberTokens[0].name"
        },
        "Rejected outcome should retain token-name normalization details"
    )
    try check(
        outcome.metrics.normalizationCount
            == outcome.diagnostics.filter { $0.severity == .info }.count,
        "Rejected normalization count should match visible info diagnostics"
    )
    try check(
        outcome.metrics.errorCount
            == outcome.diagnostics.filter { $0.severity == .error }.count,
        "Rejected error count should match visible error diagnostics"
    )
}

// MARK: - Graph validation checks

private func compileIRWithNodes(
    root: String,
    nodes: [[String: Any]],
    components: [[String: Any]] = []
) -> DesignDecodeOutcome {
    var dict: [String: Any] = [
        "version": 1,
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Test",
        "viewport": ["width": 390, "height": 844],
        "root": root,
        "nodes": nodes,
    ]
    if !components.isEmpty {
        dict["components"] = components
    }
    let data = try! JSONSerialization.data(withJSONObject: dict)
    let ir = try! JSONDecoder().decode(DesignIR.self, from: data)
    return DesignIRCompiler.compile(ir)
}

private func assertRejected(
    _ outcome: DesignDecodeOutcome,
    code: String,
    label: String
) throws {
    try check(outcome.disposition == .rejected, "\(label): should be rejected")
    try check(outcome.changeSet == nil, "\(label): rejected outcome must not contain change set")
    try check(
        outcome.diagnostics.contains { $0.code == code },
        "\(label): should have diagnostic \(code)"
    )
}

private func checkCompilerRejectsDuplicateKey() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["n2"]],
            ["key": "n2", "kind": "text", "text": "A", "layout": ["x": 0, "y": 0, "width": 50, "height": 20]],
            ["key": "n2", "kind": "text", "text": "B", "layout": ["x": 0, "y": 20, "width": 50, "height": 20]],
        ]
    )
    try assertRejected(outcome, code: "graph.duplicateKey", label: "Duplicate key")
}

private func checkCompilerRejectsUnknownRoot() throws {
    let outcome = compileIRWithNodes(
        root: "missing",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100]],
        ]
    )
    try assertRejected(outcome, code: "graph.unknownRoot", label: "Unknown root")
}

private func checkCompilerRejectsRootNotFrame() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "text", "text": "Hello", "layout": ["x": 0, "y": 0, "width": 100, "height": 100]],
        ]
    )
    try assertRejected(outcome, code: "graph.rootNotFrame", label: "Root not frame")
}

private func checkCompilerRejectsUnknownNode() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["ghost"]],
        ]
    )
    try assertRejected(outcome, code: "graph.unknownNode", label: "Unknown child node")
}

private func checkCompilerRejectsMultipleParents() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["n2", "n3"]],
            ["key": "n2", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 50], "children": ["shared"]],
            ["key": "n3", "kind": "frame", "layout": ["x": 0, "y": 50, "width": 100, "height": 50], "children": ["shared"]],
            ["key": "shared", "kind": "text", "text": "X", "layout": ["x": 0, "y": 0, "width": 50, "height": 20]],
        ]
    )
    try assertRejected(outcome, code: "graph.multipleParents", label: "Multiple parents")
}

private func checkCompilerRejectsCycle() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["n2"]],
            ["key": "n2", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 50], "children": ["n1"]],
        ]
    )
    try assertRejected(outcome, code: "graph.cycle", label: "Cycle")
}

private func checkCompilerRejectsOrphanNode() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100]],
            ["key": "orphan", "kind": "text", "text": "Lost", "layout": ["x": 0, "y": 0, "width": 50, "height": 20]],
        ]
    )
    try assertRejected(outcome, code: "graph.orphanNode", label: "Orphan node")
}

private func checkCompilerRejectsInstanceReferenceMissing() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["inst"]],
            ["key": "inst", "kind": "instance", "layout": ["x": 0, "y": 0, "width": 100, "height": 100]],
        ]
    )
    try assertRejected(outcome, code: "graph.instanceReferenceMissing", label: "Instance missing reference")
}

private func checkCompilerRejectsUnknownComponent() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["inst"]],
            ["key": "inst", "kind": "instance", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "instance": ["component": "ghost"]],
        ]
    )
    try assertRejected(outcome, code: "graph.unknownComponent", label: "Unknown component")
}

private func checkCompilerRejectsUnknownVariant() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["inst"]],
            ["key": "inst", "kind": "instance", "layout": ["x": 0, "y": 0, "width": 100, "height": 100],
             "instance": ["component": "btn", "variant": "ghost-v"]],
            ["key": "btn-root", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 40]],
        ],
        components: [
            ["key": "btn", "name": "Button", "root": "btn-root",
             "variants": [["key": "primary", "name": "Primary", "root": "btn-root"]]],
        ]
    )
    try assertRejected(outcome, code: "graph.unknownVariant", label: "Unknown variant")
}

private func checkCompilerRejectsComponentCycle() throws {
    // A component whose root contains an instance referencing itself creates a cycle.
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["inst"]],
            ["key": "inst", "kind": "instance", "layout": ["x": 0, "y": 0, "width": 100, "height": 40],
             "instance": ["component": "btn"]],
            ["key": "btn-root", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 40], "children": ["btn-inner"]],
            ["key": "btn-inner", "kind": "instance", "layout": ["x": 0, "y": 0, "width": 100, "height": 40],
             "instance": ["component": "btn"]],
        ],
        components: [
            ["key": "btn", "name": "Button", "root": "btn-root"],
        ]
    )
    try assertRejected(outcome, code: "graph.componentCycle", label: "Component cycle")
}

// MARK: - Value validation checks

private func checkCompilerRejectsNegativeWidth() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": -100, "height": 100]],
        ]
    )
    try assertRejected(outcome, code: "value.negativeSize", label: "Negative width")
}

private func checkCompilerRejectsNegativeHeight() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": -50]],
        ]
    )
    try assertRejected(outcome, code: "value.negativeSize", label: "Negative height")
}

private func checkCompilerRejectsNonFiniteLayout() throws {
    let ir = DesignIR(
        version: 1,
        pageID: UUID(uuidString: "00000000-0000-0000-0000-00000000D201")!,
        name: "Test",
        viewport: DesignIRViewport(width: 390, height: 844),
        root: "n1",
        nodes: [
            DesignIRNode(
                key: "n1",
                kind: .frame,
                layout: DesignIRLayout(x: 0, y: 0, width: Double.infinity, height: 100)
            )
        ]
    )
    let outcome = DesignIRCompiler.compile(ir)
    try assertRejected(outcome, code: "value.nonFinite", label: "Non-finite layout")
}

private func checkCompilerRejectsInvalidOpacity() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100],
             "style": ["opacity": 1.5]],
        ]
    )
    try assertRejected(outcome, code: "value.invalidOpacity", label: "Invalid opacity")
}

private func checkCompilerRejectsNegativeStrokeWidth() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100],
             "style": ["strokeWidth": -1]],
        ]
    )
    try assertRejected(outcome, code: "value.invalidStroke", label: "Negative stroke width")
}

private func checkCompilerRejectsNegativeCornerRadius() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100],
             "style": ["cornerRadius": -5]],
        ]
    )
    try assertRejected(outcome, code: "value.invalidCornerRadius", label: "Negative corner radius")
}

private func checkCompilerRejectsMissingText() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["t1"]],
            ["key": "t1", "kind": "text", "layout": ["x": 0, "y": 0, "width": 50, "height": 20]],
        ]
    )
    try assertRejected(outcome, code: "value.missingText", label: "Missing text")
}

private func checkCompilerRejectsInvalidInstancePayload() throws {
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100],
             "instance": ["component": "btn"]],
        ]
    )
    try assertRejected(outcome, code: "value.invalidInstancePayload", label: "Invalid instance payload")
}

// MARK: - Diagnostics/disposition/metrics checks

private func checkCompilerPreservesPassedDiagnostics() throws {
    let ir = try loadStrictIR()
    let passedDiag = DesignDecodeDiagnostic(
        code: "test.info",
        severity: .info,
        path: "$",
        message: "Test info"
    )
    let outcome = DesignIRCompiler.compile(ir, diagnostics: [passedDiag])
    try check(outcome.source == .designIR, "Should report designIR source")
    try check(
        outcome.diagnostics.contains { $0.code == "test.info" },
        "Passed-in diagnostic should be preserved"
    )
    try check(outcome.metrics.normalizationCount >= 1, "Info diagnostic should count as normalization")
}

private func checkCompilerSortedDiagnostics() throws {
    let ir = try loadStrictIR()
    let diags = [
        DesignDecodeDiagnostic(code: "z.last", severity: .info, path: "$.z", message: "Z"),
        DesignDecodeDiagnostic(code: "a.first", severity: .info, path: "$.a", message: "A"),
    ]
    let outcome = DesignIRCompiler.compile(ir, diagnostics: diags)
    let codes = outcome.diagnostics.map { $0.code }
    // Sorted by (path, code): $.a < $.z
    guard let aIndex = codes.firstIndex(of: "a.first"),
          let zIndex = codes.firstIndex(of: "z.last") else {
        throw CheckFailure(description: "Both diagnostics should be present")
    }
    try check(aIndex < zIndex, "Diagnostics should be sorted by (path, code)")
}

private func checkCompilerNormalizedDisposition() throws {
    let ir = try loadStrictIR()
    let infoDiag = DesignDecodeDiagnostic(
        code: "normalize.test",
        severity: .info,
        path: "$",
        message: "Normalized"
    )
    let outcome = DesignIRCompiler.compile(ir, diagnostics: [infoDiag])
    try check(outcome.disposition == .normalized, "Info-only diagnostics should produce normalized disposition")
    try check(outcome.changeSet != nil, "Normalized outcome should have change set")
    try check(outcome.metrics.normalizationCount >= 1, "Should count normalizations")
}

private func checkCompilerRecoveredDisposition() throws {
    let ir = try loadStrictIR()
    let warningDiag = DesignDecodeDiagnostic(
        code: "recover.test",
        severity: .warning,
        path: "$",
        message: "Recovered"
    )
    let outcome = DesignIRCompiler.compile(ir, diagnostics: [warningDiag])
    try check(outcome.disposition == .recovered, "Warning diagnostics should produce recovered disposition")
    try check(outcome.changeSet != nil, "Recovered outcome should have change set")
    try check(outcome.metrics.recoveryCount >= 1, "Should count recoveries")
}

private func checkCompilerRejectsPassedError() throws {
    let ir = try loadStrictIR()
    let errorDiag = DesignDecodeDiagnostic(
        code: "test.error",
        severity: .error,
        path: "$",
        message: "Test error"
    )
    let outcome = DesignIRCompiler.compile(ir, diagnostics: [errorDiag])
    try check(outcome.disposition == .rejected, "Passed-in error should yield rejected")
    try check(outcome.changeSet == nil, "Rejected outcome must not contain change set")
    try check(
        outcome.diagnostics.contains { $0.code == "test.error" },
        "Passed-in error diagnostic should be preserved"
    )
    try check(outcome.metrics.errorCount >= 1, "Should count passed-in errors")
}

// MARK: - Cross-root ownership check

private func checkCompilerRejectsCrossRootOwnership() throws {
    // A node reachable from both the document root and a component root
    // must be rejected: the owner map must reject nodes reached from multiple roots.
    let outcome = compileIRWithNodes(
        root: "n1",
        nodes: [
            ["key": "n1", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 100, "height": 100], "children": ["shared"]],
            ["key": "shared", "kind": "frame", "layout": ["x": 0, "y": 0, "width": 50, "height": 50]],
        ],
        components: [
            ["key": "btn", "name": "Button", "root": "shared"],
        ]
    )
    try assertRejected(outcome, code: "graph.multipleParents", label: "Cross-root ownership")
}

// MARK: - Task 4: Four-state disposition checks

private func loadFixture(_ name: String) throws -> String {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/\(name)")
    return try String(contentsOf: fixtureURL, encoding: .utf8)
}

private func checkStrictIRFixtureDisposition() throws {
    let json = try loadFixture("design-ir-strict.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .designIR, "Strict IR fixture should report designIR source")
    try check(outcome.disposition == .strict, "Strict IR fixture should be strict")
    try check(outcome.changeSet != nil, "Strict IR should produce a change set")
    try check(outcome.diagnostics.isEmpty, "Strict IR should have no diagnostics")
}

private func checkNormalizedIRFixtureDisposition() throws {
    let json = try loadFixture("design-ir-normalized.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .designIR, "Normalized IR fixture should report designIR source")
    try check(outcome.disposition == .normalized, "Normalized IR fixture should be normalized")
    try check(outcome.changeSet != nil, "Normalized IR should produce a change set")
    try check(
        outcome.diagnostics.contains { $0.code == "normalize.numberString" },
        "Normalized IR should have normalize.numberString diagnostic"
    )
    try check(
        outcome.diagnostics.contains { $0.code == "normalize.kindAlias" },
        "Normalized IR should have normalize.kindAlias diagnostic"
    )
}

private func checkStrictLegacyObjectDisposition() throws {
    let pageID = "00000000-0000-0000-0000-00000000D201"
    let json = """
    {
      "pageID": "\(pageID)",
      "document": {
        "schemaVersion": 12,
        "id": "00000000-0000-0000-0000-00000000D301",
        "pageID": "\(pageID)",
        "name": "Strict Legacy",
        "root": {
          "id": "00000000-0000-0000-0000-00000000D302",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": []
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .legacyDocument, "Strict legacy should report legacyDocument source")
    try check(outcome.disposition == .strict, "Valid legacy object should be strict")
    try check(outcome.changeSet != nil, "Strict legacy should produce a change set")
}

private func checkNestedDocumentStringDisposition() throws {
    let json = try loadFixture("design-legacy-nested-document.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .legacyDocument, "Nested document should report legacyDocument source")
    try check(outcome.disposition == .recovered, "Nested document string should be recovered")
    try check(outcome.changeSet != nil, "Recovered nested document should produce a change set")
    try check(
        outcome.diagnostics.contains { $0.code == "legacy.nestedDocumentString" },
        "Nested document should have legacy.nestedDocumentString diagnostic"
    )
}

private func checkTrailingCommaDisposition() throws {
    let json = """
    {
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "document": {
        "schemaVersion": 12,
        "id": "00000000-0000-0000-0000-00000000D401",
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Trailing Comma",
        "root": {
          "id": "00000000-0000-0000-0000-00000000D402",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [],
        },
      },
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .normalized, "Trailing comma should produce normalized")
    try check(outcome.changeSet != nil, "Trailing comma normalization should produce a change set")
    try check(
        outcome.diagnostics.contains { $0.code == "normalize.trailingComma" },
        "Trailing comma should have normalize.trailingComma diagnostic"
    )
}

private func checkTruncatedIRFixtureDisposition() throws {
    let json = try loadFixture("design-ir-truncated.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Truncated IR fixture should be rejected")
    try check(outcome.changeSet == nil, "Rejected truncated IR must not contain change set")
    try check(
        outcome.diagnostics.contains { $0.code == "json.truncated" },
        "Truncated IR should have json.truncated diagnostic"
    )
}

private func checkInvalidJSONDisposition() throws {
    let json = #"{"version":1,"pageID":"00000000-0000-0000-0000-00000000D201","name":"X","viewport":{"width":390,"height":844},"root":"r","nodes":[{"key":"r","kind":"frame","layout":{"x":0,"y":0,"width":100,"height":100}}]}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Invalid JSON with extra braces should be rejected")
    try check(
        outcome.diagnostics.contains { $0.code == "json.invalid" },
        "Damaged JSON should have json.invalid diagnostic"
    )
}

private func checkLegacyNonUUIDDisposition() throws {
    let json = """
    {
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "document": {
        "schemaVersion": 12,
        "id": "NOT_A_UUID",
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Bad ID",
        "root": {
          "id": "00000000-0000-0000-0000-00000000D502",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": []
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .legacyDocument, "Non-UUID legacy should report legacyDocument source")
    try check(outcome.disposition == .rejected, "Non-UUID ID should be rejected")
    try check(outcome.changeSet == nil, "Rejected non-UUID must not contain change set")
    try check(
        outcome.diagnostics.contains { $0.code == "legacy.invalidUUID" },
        "Non-UUID should have legacy.invalidUUID diagnostic"
    )
}

private func checkLegacyDuplicateIDDisposition() throws {
    let json = """
    {
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "document": {
        "schemaVersion": 12,
        "id": "00000000-0000-0000-0000-00000000D601",
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Dup ID",
        "root": {
          "id": "00000000-0000-0000-0000-00000000D602",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [
            {
              "id": "00000000-0000-0000-0000-00000000D602",
              "type": "text",
              "x": 0, "y": 0, "width": 100, "height": 20,
              "text": "Dup",
              "children": []
            }
          ]
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Duplicate ID should be rejected")
    try check(
        outcome.diagnostics.contains { $0.code == "legacy.duplicateID" },
        "Duplicate ID should have legacy.duplicateID diagnostic"
    )
}

private func checkLegacyCornerRadiusArrayDisposition() throws {
    let json = """
    {
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "document": {
        "schemaVersion": 12,
        "id": "00000000-0000-0000-0000-00000000D701",
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Corner Array",
        "root": {
          "id": "00000000-0000-0000-0000-00000000D702",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [
            {
              "id": "00000000-0000-0000-0000-00000000D703",
              "type": "rect",
              "x": 10, "y": 10, "width": 100, "height": 100,
              "cornerRadius": [16, 16, 16, 4],
              "children": []
            }
          ]
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Corner radius array should be rejected")
    try check(
        outcome.diagnostics.contains { $0.code == "legacy.lossyCornerRadius" },
        "Corner radius array should have legacy.lossyCornerRadius diagnostic"
    )
}

// MARK: - Task 4: Outcome policy checks

private func checkStrictOutcomeCanApply() throws {
    let json = try loadFixture("design-ir-strict.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .strict, "Precondition: strict")
    try check(outcome.canApply, "Strict outcome should be applicable")
    try check(!outcome.requiresRepairConfirmation, "Strict should not require repair confirmation")
}

private func checkNormalizedOutcomeCanApply() throws {
    let json = try loadFixture("design-ir-normalized.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .normalized, "Precondition: normalized")
    try check(outcome.canApply, "Normalized outcome should be applicable")
    try check(!outcome.requiresRepairConfirmation, "Normalized should not require repair confirmation")
}

private func checkRecoveredOutcomeCanApply() throws {
    let json = try loadFixture("design-legacy-nested-document.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .recovered, "Precondition: recovered")
    try check(outcome.canApply, "Recovered outcome should be applicable")
    try check(outcome.requiresRepairConfirmation, "Recovered should require repair confirmation")
}

private func checkRejectedOutcomeCannotApply() throws {
    let json = try loadFixture("design-ir-truncated.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Precondition: rejected")
    try check(!outcome.canApply, "Rejected outcome must not be applicable")
    try check(!outcome.requiresRepairConfirmation, "Rejected should not require repair confirmation")
}

// MARK: - Review finding 1: document.id == pageID not duplicate

private func checkLegacyDocumentIDEqualsPageIDNotDuplicate() throws {
    let sharedID = "00000000-0000-0000-0000-00000000DAAA"
    let json = """
    {
      "pageID": "\(sharedID)",
      "document": {
        "schemaVersion": 12,
        "id": "\(sharedID)",
        "pageID": "\(sharedID)",
        "name": "Same IDs",
        "root": {
          "id": "00000000-0000-0000-0000-00000000DAAB",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": []
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .strict, "document.id == pageID should be strict, not duplicate")
    try check(
        !outcome.diagnostics.contains { $0.code == "legacy.duplicateID" },
        "document metadata IDs must not appear in the content duplicate pool"
    )
}

// MARK: - Review finding 2: responsive + numberToken normalization (strengthened)

private func checkIRResponsiveNumericStringNormalization() throws {
    // IR responsive uses DesignIRLayout: only x/y/width/height — no fontSize.
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Responsive",
      "viewport": {"width": "390", "height": "844"},
      "root": "screen",
      "nodes": [
        {
          "key": "screen",
          "kind": "frame",
          "layout": {"x": "0", "y": "0", "width": "390", "height": "844"},
          "children": ["card"],
          "responsive": {
            "compact": {"x": "0", "y": "0", "width": "320", "height": "100"},
            "regular": {"x": "10", "y": "10", "width": "768", "height": "200"}
          }
        },
        {
          "key": "card",
          "kind": "text",
          "text": "Hi",
          "layout": {"x": 0, "y": 0, "width": 100, "height": 20}
        }
      ]
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .normalized, "IR responsive numeric strings should normalize")
    // viewport
    let vpW = outcome.diagnostics.first { $0.path == "$.viewport.width" && $0.code == "normalize.numberString" }
    try check(vpW != nil, "Should normalize $.viewport.width")
    try check(vpW?.before == "390", "viewport.width before should be '390'")
    try check(vpW?.after == "390.0", "viewport.width after should be '390.0'")
    // layout
    let layoutX = outcome.diagnostics.first { $0.path == "$.nodes[0].layout.x" && $0.code == "normalize.numberString" }
    try check(layoutX != nil, "Should normalize $.nodes[0].layout.x")
    // compact responsive
    let compactW = outcome.diagnostics.first { $0.path == "$.nodes[0].responsive.compact.width" && $0.code == "normalize.numberString" }
    try check(compactW != nil, "Should normalize compact.width")
    try check(compactW?.before == "320", "compact.width before should be '320'")
    try check(compactW?.after == "320.0", "compact.width after should be '320.0'")
    // regular responsive
    let regularW = outcome.diagnostics.first { $0.path == "$.nodes[0].responsive.regular.width" && $0.code == "normalize.numberString" }
    try check(regularW != nil, "Should normalize regular.width")
    // normalizationCount: viewport(2) + layout(4) + compact(4) + regular(4) = 14
    try check(outcome.metrics.normalizationCount == 14, "normalizationCount should be 14, got \(outcome.metrics.normalizationCount)")
}

private func checkIRNumberTokenNumericStringNormalization() throws {
    let json = """
    {
      "version": 1,
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "name": "Tokens",
      "viewport": {"width": 390, "height": 844},
      "root": "screen",
      "nodes": [
        {
          "key": "screen",
          "kind": "frame",
          "layout": {"x": 0, "y": 0, "width": 390, "height": 844}
        }
      ],
      "numberTokens": [
        {"key": "sm", "name": "space.sm", "value": "8"}
      ]
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .normalized, "IR numberToken value string should normalize")
    let tokenDiag = outcome.diagnostics.first { $0.path == "$.numberTokens[0].value" && $0.code == "normalize.numberString" }
    try check(tokenDiag != nil, "Should have diagnostic at $.numberTokens[0].value")
    try check(tokenDiag?.before == "8", "before should be '8'")
    try check(tokenDiag?.after == "8.0", "after should be '8.0'")
    try check(outcome.metrics.normalizationCount == 1, "normalizationCount should be 1, got \(outcome.metrics.normalizationCount)")
}

private func checkLegacyResponsiveNumericStringNormalization() throws {
    let json = """
    {
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "document": {
        "schemaVersion": 12,
        "id": "00000000-0000-0000-0000-00000000DB01",
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Legacy Responsive",
        "root": {
          "id": "00000000-0000-0000-0000-00000000DB02",
          "type": "frame",
          "x": "0", "y": "0", "width": "390", "height": "844",
          "responsive": {
            "phone": {"x": "0", "y": "0", "width": "320", "height": "100", "fontSize": "12"},
            "tablet": {"x": "10", "y": "10", "width": "768", "height": "200"},
            "desktop": {"x": "20", "y": "20", "width": "1024", "height": "600"}
          },
          "children": []
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .normalized, "Legacy responsive numeric strings should normalize")
    // phone
    let phoneFS = outcome.diagnostics.first { $0.path == "$.root.responsive.phone.fontSize" && $0.code == "normalize.numberString" }
    try check(phoneFS != nil, "Should normalize phone.fontSize")
    try check(phoneFS?.before == "12", "phone.fontSize before should be '12'")
    try check(phoneFS?.after == "12.0", "phone.fontSize after should be '12.0'")
    // tablet
    let tabletW = outcome.diagnostics.first { $0.path == "$.root.responsive.tablet.width" && $0.code == "normalize.numberString" }
    try check(tabletW != nil, "Should normalize tablet.width")
    // desktop
    let desktopW = outcome.diagnostics.first { $0.path == "$.root.responsive.desktop.width" && $0.code == "normalize.numberString" }
    try check(desktopW != nil, "Should normalize desktop.width")
    // node numeric fields: x, y, width, height = 4; phone(5) + tablet(4) + desktop(4) = 13; total = 17
    try check(outcome.metrics.normalizationCount == 17, "normalizationCount should be 17, got \(outcome.metrics.normalizationCount)")
}

private func checkLegacyNumberTokenNumericStringNormalization() throws {
    let json = """
    {
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "document": {
        "schemaVersion": 12,
        "id": "00000000-0000-0000-0000-00000000DB11",
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Legacy Tokens",
        "numberTokens": [{"id": "00000000-0000-0000-0000-00000000DB12", "name": "space.sm", "value": "8"}],
        "root": {
          "id": "00000000-0000-0000-0000-00000000DB13",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": []
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .normalized, "Legacy numberToken value string should normalize")
    let tokenDiag = outcome.diagnostics.first { $0.path == "$.numberTokens[0].value" && $0.code == "normalize.numberString" }
    try check(tokenDiag != nil, "Should have diagnostic at $.numberTokens[0].value")
    try check(tokenDiag?.before == "8", "before should be '8'")
    try check(tokenDiag?.after == "8.0", "after should be '8.0'")
    try check(outcome.metrics.normalizationCount == 1, "normalizationCount should be 1, got \(outcome.metrics.normalizationCount)")
}

// MARK: - Review finding 3: per-corner radii rejection (strengthened)

private func checkLegacyPerCornerRadiiRejected() throws {
    let json = """
    {
      "pageID": "00000000-0000-0000-0000-00000000D201",
      "document": {
        "schemaVersion": 12,
        "id": "00000000-0000-0000-0000-00000000DC01",
        "pageID": "00000000-0000-0000-0000-00000000D201",
        "name": "Per-Corner",
        "root": {
          "id": "00000000-0000-0000-0000-00000000DC02",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [{
            "id": "00000000-0000-0000-0000-00000000DC03",
            "type": "frame",
            "x": 10, "y": 10, "width": 100, "height": 100,
            "radiusTopLeft": 12,
            "radiusTopRight": 12,
            "radiusBottomLeft": 12,
            "radiusBottomRight": 4,
            "children": []
          }]
        }
      }
    }
    """
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Per-corner radii should be rejected")
    try check(outcome.changeSet == nil, "Rejected must not contain change set")
    // All four lossy diagnostics must be present
    let lossyDiags = outcome.diagnostics.filter { $0.code == "legacy.lossyCornerRadius" }
    try check(lossyDiags.count == 4, "Should have exactly 4 lossyCornerRadius diagnostics, got \(lossyDiags.count)")
    let paths = Set(lossyDiags.map(\.path))
    try check(paths.contains("$.root.children[0].radiusTopLeft"), "Must have radiusTopLeft path")
    try check(paths.contains("$.root.children[0].radiusTopRight"), "Must have radiusTopRight path")
    try check(paths.contains("$.root.children[0].radiusBottomLeft"), "Must have radiusBottomLeft path")
    try check(paths.contains("$.root.children[0].radiusBottomRight"), "Must have radiusBottomRight path")
}

// MARK: - Review finding 4: source-identifiable malformed JSON (strengthened + adversarial)

private func checkMalformedJSONSourceClassification() throws {
    // Damaged suffix with top-level "document" → legacyDocument + json.invalid
    let json = #"{"pageID":"00000000-0000-0000-0000-00000000D201","document":{"id":"00000000-0000-0000-0000-00000000DD01","name":"X"}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Damaged suffix should be rejected")
    try check(outcome.source == .legacyDocument, "Top-level document key should classify as legacyDocument")
    try check(
        outcome.diagnostics.contains { $0.code == "json.invalid" },
        "Damaged suffix should contain json.invalid"
    )

    // Damaged suffix with top-level version/root/nodes → designIR + json.invalid
    let json2 = #"{"version":1,"pageID":"00000000-0000-0000-0000-00000000D201","name":"X","viewport":{"width":390,"height":844},"root":"r","nodes":[{"key":"r","kind":"frame","layout":{"x":0,"y":0,"width":100,"height":100}}]}}"#
    let outcome2 = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json2)
    try check(outcome2.disposition == .rejected, "Damaged IR suffix should be rejected")
    try check(outcome2.source == .designIR, "Top-level version/root/nodes should classify as designIR")
    try check(
        outcome2.diagnostics.contains { $0.code == "json.invalid" },
        "Damaged IR suffix should contain json.invalid"
    )
}

private func checkMalformedJSONKeysInsideStringsNotClassified() throws {
    // Keys "document" and "version" appear only inside string values — unknown
    let json = #"{"data":"document version root nodes","items":[{"key":"value"}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Damaged JSON should be rejected")
    try check(outcome.source == .unknown, "Keys inside strings should not classify source")
    try check(
        outcome.diagnostics.contains { $0.code == "json.invalid" },
        "Keys-inside-strings case should contain json.invalid"
    )
}

private func checkAdversarialTopLevelValueNotClassified() throws {
    // Top-level value exactly "document" — not a key, should not classify as legacy
    let json = #"{"key":"document","other":"version","more":"root","extra":"nodes"}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .unknown, "Top-level value 'document' should not classify as legacy")
    // Top-level values version/root/nodes — not keys, should not classify as IR
    let json2 = #"{"a":"version","b":"root","c":"nodes"}}"#
    let outcome2 = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json2)
    try check(outcome2.source == .unknown, "Top-level values version/root/nodes should not classify as IR")
}

private func checkAdversarialNestedDocumentNotClassified() throws {
    // "document" appears only inside a nested object — should not classify as legacy
    let json = #"{"wrapper":{"document":{"id":"00000000-0000-0000-0000-00000000DD02"}}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .unknown, "Nested 'document' key should not classify as legacy")
}

private func checkAdversarialEscapedKeyNotClassified() throws {
    // "document" is spelled with an escape sequence — should not classify
    let json = #"{\"pageID\":\"00000000-0000-0000-0000-00000000D201\",\"\u{64}ocument\":{\"name\":\"X\"}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .unknown, "Escaped key spelling should not falsely classify")
}

private func checkAdversarialDamagedSuffixBracesNotClassified() throws {
    // Prefix object has NO source-identifying keys (only pageID). The trailing
    // second object contains wrapper.document — if the scanner leaks past the
    // first `}` at depth 0 it would see "document" and misclassify as legacyDocument.
    // Two top-level objects separated by a comma is invalid JSON.
    let json = #"{"pageID":"00000000-0000-0000-0000-00000000D201"},{"wrapper":{"document":1}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Two top-level objects must be rejected")
    try check(
        outcome.source == .unknown,
        "Prefix has no source keys; suffix document must not leak — expected unknown, got \(outcome.source)"
    )
    try check(
        outcome.diagnostics.contains { $0.code == "json.invalid" },
        "Two top-level objects must produce json.invalid"
    )
}

private func checkMalformedLegacySourceRetained() throws {
    // Terminal brace present, top-level document key, but value has unquoted key → json.invalid
    let json = #"{"pageID":"00000000-0000-0000-0000-00000000D201","document":{"schemaVersion":12,bad:1}}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .legacyDocument, "Identifiable legacy prefix should retain source")
    try check(outcome.diagnostics.contains { $0.code == "json.invalid" }, "Syntactically invalid → json.invalid")
}

private func checkMalformedIRSourceRetained() throws {
    // Terminal brace present, top-level IR keys identifiable, but unquoted key in value → json.invalid
    let json = #"{"version":1,"pageID":"00000000-0000-0000-0000-00000000D201","name":"X","viewport":{"width":390,height:844},"root":"r","nodes":[]}"#
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.source == .designIR, "Identifiable IR prefix should retain source")
    try check(outcome.diagnostics.contains { $0.code == "json.invalid" }, "Syntactically invalid IR → json.invalid")
}

// MARK: - Task 7: Domain action policy checks

private func checkStrictProposalActions() throws {
    let json = try loadFixture("design-ir-strict.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .strict, "Precondition: strict")
    let actions = outcome.proposalActions
    try check(actions.canApply, "Strict: canApply")
    try check(!actions.requiresConfirmation, "Strict: no confirmation")
    try check(!actions.canRetry, "Strict: no retry")
    try check(!actions.canUseHTML, "Strict: no HTML fallback")
    try check(actions.canDismiss, "Strict: canDismiss")
}

private func checkNormalizedProposalActions() throws {
    let json = try loadFixture("design-ir-normalized.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .normalized, "Precondition: normalized")
    let actions = outcome.proposalActions
    try check(actions.canApply, "Normalized: canApply")
    try check(!actions.requiresConfirmation, "Normalized: no confirmation")
    try check(!actions.canRetry, "Normalized: no retry")
    try check(!actions.canUseHTML, "Normalized: no HTML fallback")
    try check(actions.canDismiss, "Normalized: canDismiss")
}

private func checkRecoveredProposalActions() throws {
    let json = try loadFixture("design-legacy-nested-document.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .recovered, "Precondition: recovered")
    let actions = outcome.proposalActions
    try check(actions.canApply, "Recovered: canApply")
    try check(actions.requiresConfirmation, "Recovered: requires confirmation")
    try check(!actions.canRetry, "Recovered: no retry")
    try check(!actions.canUseHTML, "Recovered: no HTML fallback")
    try check(actions.canDismiss, "Recovered: canDismiss")
}

private func checkRejectedProposalActions() throws {
    let json = try loadFixture("design-ir-truncated.json")
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    try check(outcome.disposition == .rejected, "Precondition: rejected")
    let actions = outcome.proposalActions
    try check(!actions.canApply, "Rejected: never canApply")
    try check(!actions.requiresConfirmation, "Rejected: no confirmation")
    try check(actions.canRetry, "Rejected: canRetry")
    try check(actions.canUseHTML, "Rejected: canUseHTML")
    try check(actions.canDismiss, "Rejected: canDismiss")
}
