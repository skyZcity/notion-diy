import Foundation
import NotionDIYCore

func runDesignIRChecks() throws {
    try checkRejectedOutcomeHasNoChangeSet()
    try checkTruncatedDesignJSONIsRejected()
    try checkStrictDesignIRDecodes()
    try checkDesignIRRejectsUnknownTopLevelField()
    try checkDesignIRRejectsUnknownNodeKind()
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
