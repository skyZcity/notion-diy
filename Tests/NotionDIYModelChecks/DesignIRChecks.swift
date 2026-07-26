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
