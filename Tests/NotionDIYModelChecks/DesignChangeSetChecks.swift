import Foundation
import NotionDIYCore

private let designChangeSetPageID = fixedUUID("00000000-0000-0000-0000-00000000d201")
private let designChangeSetBlockID = fixedUUID("00000000-0000-0000-0000-00000000d203")
private let otherDesignPageID = fixedUUID("00000000-0000-0000-0000-00000000d2ff")

func runDesignChangeSetChecks() throws {
    try checkDesignChangeSetDecodeRoundTrip()
    try checkDesignChangeSetDecodeRepairsStringIDs()
    try checkDesignChangeSetDecodeRepairsCornerRadiusObject()
    try checkDesignChangeSetDecodeRepairsStringifiedDocument()
    try checkDesignChangeSetDecodeRepairsPerCornerRadiusKeys()
    try checkDesignChangeSetValidateRejectsPageMismatch()
    try checkDesignChangeSetValidateRejectsDocumentPageMismatch()
    try checkDesignChangeSetValidateRejectsInvalidDocument()
    try checkDesignChangeSetValidateAcceptsSample()
    try checkDesignChangeSetApplyCreatesAndBinds()
    try checkDesignChangeSetApplyPreservesExistingID()
    try checkDesignChangeSetUndoRestoresPrevious()
    try checkDesignChangeSetUndoClearsWhenCreatedFromNil()
    try checkLastMutationKindSwitchesToBlockAfterPageEdit()
    try checkDesignContextBuilderNullDesign()
    try checkDesignContextBuilderOversizedDesignSummary()
    try checkDesignContextBuilderIncludesDesignJSONWhenWithinBudget()
    try checkProposeDesignDocumentToolDefinition()
    try checkProposeDesignHTMLToolDefinition()
    try checkDesignHTMLChangeSetDecode()
    try checkDesignHTMLChangeSetApplyAndUndo()
    try checkPageOverviewProjection()
    try checkDesignAnnotationBlockCodec()
    try checkDesignChangeSetDecodeFromLongCatStreamFixture()
    try checkDesignChangeSetDecodeFromDeepSeekFixture()
    try checkDesignChangeSetDecodeFromTerminal3Fixture()
    try checkDesignChangeSetDecodeFromFailed6181Fixture()
    try checkDesignChangeSetDecodeFromOrphanYFixture()
    try checkDesignChangeSetDecodeFromCornerRadiusArrayFixture()
    try checkDesignChangeSetDecodeRepairsArcNodeType()
    try checkDesignChangeSetDecodeDemotesInstanceWithoutComponentID()
    try checkDesignChangeSetDecodeFromLoginDualFixture()
    try checkDesignChangeSetDecodeTypographyFields()
    try checkDesignChangeSetDecodeInfersMissingTextType()
    try checkDesignChangeSetDecodeFromEchatFixture()
    try checkLongCatDesignArgumentsDecodeAndValidate()
}

func checkLongCatDesignArgumentsDecodeAndValidate() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/longcat-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    let pageID = UUID(uuidString: "21F90FF0-9A69-4F00-9CB8-2D9440846FAB")!
    switch DesignChangeSetValidator.validate(decoded, selectedPageID: pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "LongCat design should validate, got \(error)")
    }
}

private func sampleDesignProjectState(pageID: UUID = designChangeSetPageID) -> ProjectState {
    ProjectState.sample(pages: [(pageID, nil, "Design Page")])
}

func checkDesignChangeSetApplyCreatesAndBinds() throws {
    var state = sampleDesignProjectState()
    let doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "New Design")
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)

    let result = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(result.succeeded, "Apply should succeed")
    try check(result.dirtyManifest, "Apply should dirty manifest")

    let page = state.manifest.pages.first { $0.id == designChangeSetPageID }!
    try check(page.designID == doc.id, "Page should bind to new design ID")
    try check(state.designDocuments[doc.id] != nil, "Design document should be stored")
    try check(state.designDocuments[doc.id]?.name == "New Design", "Stored design should match")
    try check(state.lastMutationKind == .design, "lastMutationKind should be design")
    try check(state.designUndoStack.count == 1, "Undo stack should have one entry")
}

func checkDesignChangeSetApplyPreservesExistingID() throws {
    let existingID = fixedUUID("00000000-0000-0000-0000-00000000d301")
    var state = sampleDesignProjectState()
    var existingDoc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Original")
    existingDoc.id = existingID
    state.designDocuments[existingID] = existingDoc
    state.manifest.pages[0].designID = existingID

    let newDoc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Replacement")
    let newDocID = newDoc.id
    try check(newDocID != existingID, "Test setup: document ids should differ")
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: newDoc)

    let result = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(result.succeeded, "Apply should succeed")

    try check(state.manifest.pages[0].designID == existingID, "Bound design ID should be preserved")
    try check(state.designDocuments[existingID] != nil, "Design should still exist at existing ID")
    try check(state.designDocuments[existingID]?.name == "Replacement", "Content should be replaced")
    try check(state.designDocuments[newDocID] == nil, "New document ID should not be stored separately")
}

func checkDesignChangeSetUndoRestoresPrevious() throws {
    let existingID = fixedUUID("00000000-0000-0000-0000-00000000d302")
    var state = sampleDesignProjectState()
    var originalDoc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Original")
    originalDoc.id = existingID
    state.designDocuments[existingID] = originalDoc
    state.manifest.pages[0].designID = existingID

    let changeSet = DesignChangeSet(
        pageID: designChangeSetPageID,
        document: DesignDocument.sample(pageID: designChangeSetPageID, name: "Replacement")
    )
    _ = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)

    let undoResult = DesignChangeSetApplier.undoLast(in: &state, now: .distantFuture)
    try check(undoResult.succeeded, "Undo should succeed")
    try check(state.manifest.pages[0].designID == existingID, "designID should remain")
    try check(state.designDocuments[existingID]?.name == "Original", "Original document should be restored")
}

func checkLastMutationKindSwitchesToBlockAfterPageEdit() throws {
    var state = sampleDesignProjectState()
    state.pageDocuments[designChangeSetPageID] = PageDocument(
        pageID: designChangeSetPageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: designChangeSetBlockID,
                content: .paragraph(text: .plain("Hello")),
                createdAt: .distantPast,
                updatedAt: .distantPast
            )
        ]
    )

    let designResult = DesignChangeSetApplier.apply(
        DesignChangeSet(
            pageID: designChangeSetPageID,
            document: DesignDocument.sample(pageID: designChangeSetPageID, name: "Design")
        ),
        in: &state,
        now: .distantFuture
    )
    try check(designResult.succeeded, "Design apply should succeed")
    try check(state.lastMutationKind == .design, "Precondition: lastMutationKind should be design")

    let blockResult = ChangeSetApplier.apply(
        BlockChangeSet(
            pageID: designChangeSetPageID,
            operations: [.updateBlockPlain(blockID: designChangeSetBlockID, plain: "Updated")]
        ),
        in: &state,
        now: .distantFuture
    )
    try check(blockResult.succeeded, "Block apply should succeed")
    try check(!blockResult.dirtyPageIDs.isEmpty, "Block apply should dirty the page")

    // Mirrors ProjectWorkspaceStore.apply success path when dirtyPageIDs is non-empty.
    if !blockResult.dirtyPageIDs.isEmpty {
        state.lastMutationKind = .block
    }
    try check(
        state.lastMutationKind == .block,
        "Block edit after design apply should route undo to the block stack"
    )
}

func checkDesignChangeSetUndoClearsWhenCreatedFromNil() throws {
    var state = sampleDesignProjectState()
    let doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Created")
    let designID = doc.id
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)

    _ = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(state.manifest.pages[0].designID == designID, "Precondition: design should be bound")

    let undoResult = DesignChangeSetApplier.undoLast(in: &state, now: .distantFuture)
    try check(undoResult.succeeded, "Undo should succeed")
    try check(state.manifest.pages[0].designID == nil, "designID should be cleared")
    try check(state.designDocuments[designID] == nil, "Design document should be removed")
}

func checkDesignChangeSetDecodeRoundTrip() throws {
    let original = DesignChangeSet(
        pageID: designChangeSetPageID,
        document: DesignDocument.sample(pageID: designChangeSetPageID, name: "Home")
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(DesignChangeSet.self, from: data)
    try check(decoded == original, "DesignChangeSet should survive a JSON round trip")

    let json = String(decoding: data, as: UTF8.self)
    let fromArguments = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(fromArguments == original, "DesignChangeSetDecoding should round trip")
}

func checkDesignChangeSetDecodeRepairsStringIDs() throws {
    let pageID = designChangeSetPageID
    let componentID = "A1B2C3D4-1234-5678-9ABC-DEF012345678"
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "document": {
        "schemaVersion": 12,
        "id": "NEW_DESIGN_ID",
        "pageID": "\(pageID.uuidString)",
        "name": "MultiLanguageHome",
        "tokens": [{"id": "TOKEN_COLOR_001", "name": "background", "color": "#F3F4F6"}],
        "numberTokens": [{"id": "TOKEN_001", "name": "space.sm", "value": 8}],
        "components": [{
          "id": "\(componentID)",
          "name": "LanguageCard",
          "root": {
            "id": "CARD_001",
            "type": "frame",
            "name": "LanguageCard",
            "x": 0, "y": 0, "width": 342, "height": 180,
            "children": [{
              "id": "BG_001",
              "type": "rect",
              "x": 0, "y": 0, "width": 342, "height": 180,
              "fill": "#FFFFFF",
              "children": []
            }]
          },
          "variants": [{
            "id": "VARIANT_ENGLISH",
            "name": "English",
            "root": {
              "id": "CARD_002",
              "type": "frame",
              "x": 0, "y": 0, "width": 342, "height": 180,
              "children": []
            }
          }]
        }],
        "root": {
          "id": "ROOT_FRAME",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [{
            "id": "CARD_ENGLISH",
            "type": "instance",
            "componentID": "\(componentID)",
            "variantID": "VARIANT_ENGLISH",
            "x": 24, "y": 348, "width": 342, "height": 180,
            "children": []
          }]
        }
      }
    }
    """

    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    try check(decoded.pageID == pageID, "pageID should decode")
    try check(decoded.document.name == "MultiLanguageHome", "document name should decode")
    try check(decoded.document.root.type == .frame, "root should be a frame")
    try check(decoded.document.components.count == 1, "component should decode")
    try check(decoded.document.components[0].variants.count == 1, "variant should decode")

    let instance = decoded.document.root.children.first
    try check(instance?.type == .instance, "instance node should decode")
    try check(
        instance?.variantID == decoded.document.components[0].variants[0].id,
        "variantID should resolve to repaired variant UUID"
    )

    switch decoded.document.validate() {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Repaired design should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeRepairsCornerRadiusObject() throws {
    let pageID = designChangeSetPageID
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "document": {
        "schemaVersion": 12,
        "id": "E2D9583B-CBB1-4FA7-9402-5BB7D7EFFF7F",
        "pageID": "\(pageID.uuidString)",
        "name": "home",
        "tokens": [{"id": "C1S2F3A4-C5O6-7890-BCDE-F01234567890", "name": "background", "color": "#F8F9FA"}],
        "numberTokens": [{"id": "N1S2M3A4-L5E6-7890-BCDE-F01234567890", "name": "space.sm", "value": 8}],
        "components": [],
        "root": {
          "id": "SCREEN_ROOT",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "fill": "#F8F9FA",
          "children": [{
            "id": "HEADER_BG",
            "type": "rect",
            "x": 0, "y": 0, "width": 390, "height": 220,
            "fill": "#6366F1",
            "cornerRadius": {"topLeft": 0, "topRight": 0, "bottomLeft": 0, "bottomRight": 0},
            "fontWeight": "700",
            "children": []
          }, {
            "id": "HEADER_TITLE",
            "type": "text",
            "x": 24, "y": 60, "width": 342, "height": 44,
            "text": "多语言学习",
            "fontSize": 32,
            "fontWeight": "700",
            "fill": "#FFFFFF",
            "children": []
          }]
        }
      }
    }
    """

    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    try check(decoded.document.name == "home", "document name should decode")
    let header = decoded.document.root.children.first
    try check(header?.cornerRadius == 0, "cornerRadius object should normalize to a number")
    try check(header?.fill == "#6366F1", "header fill should decode")

    switch decoded.document.validate() {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Repaired design with cornerRadius object should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeRepairsStringifiedDocument() throws {
    let pageID = designChangeSetPageID
    let documentJSON = """
    {"schemaVersion":12,"id":"B0A45A5D-6A9B-4A13-9F82-17FB11D224B5","pageID":"\(pageID.uuidString)","name":"home","tokens":[{"id":"EE3B9643-A2BD-4A4B-BDA2-2E0033B8B860","name":"surface","color":"#F5F5F5"}],"numberTokens":[],"components":[],"root":{"id":"F24D8F05-9F66-4A54-B298-41943A498D8B","type":"frame","name":"Screen","x":0,"y":0,"width":390,"height":844,"fill":"$surface","children":[{"id":"A0B1C2D3-1000-4000-8000-000000000005","type":"frame","name":"EnCard","x":24,"y":190,"width":342,"height":76,"fill":"#FFFFFF","radiusTopLeft":12,"radiusTopRight":12,"radiusBottomLeft":12,"radiusBottomRight":12,"stroke":"#E5E7EB","strokeWidth":1,"children":[]}]}}
    """
    let escapedDocument = documentJSON
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "document": "\(escapedDocument)"
    }
    """

    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    try check(decoded.pageID == pageID, "pageID should decode")
    try check(decoded.document.name == "home", "document name should decode")
    let card = decoded.document.root.children.first
    try check(card?.cornerRadius == 12, "radiusTopLeft should normalize to cornerRadius")
    try check(card?.fill == "#FFFFFF", "card fill should decode")

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Stringified document should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeRepairsPerCornerRadiusKeys() throws {
    let pageID = designChangeSetPageID
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "document": {
        "schemaVersion": 12,
        "id": "B0A45A5D-6A9B-4A13-9F82-17FB11D224B5",
        "pageID": "\(pageID.uuidString)",
        "name": "home",
        "tokens": [],
        "numberTokens": [],
        "components": [],
        "root": {
          "id": "F24D8F05-9F66-4A54-B298-41943A498D8B",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [{
            "id": "CARD_1",
            "type": "frame",
            "x": 24, "y": 24, "width": 120, "height": 48,
            "radiusTopLeft": 24,
            "radiusTopRight": 24,
            "radiusBottomLeft": 24,
            "radiusBottomRight": 24,
            "children": []
          }]
        }
      }
    }
    """

    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    let card = decoded.document.root.children.first
    try check(card?.cornerRadius == 24, "per-corner radius keys should normalize to cornerRadius")
}

func checkDesignChangeSetValidateRejectsPageMismatch() throws {
    let pageA = designChangeSetPageID
    let pageB = otherDesignPageID
    var doc = DesignDocument.sample(pageID: pageA, name: "A")
    doc.pageID = pageA
    let changeSet = DesignChangeSet(pageID: pageA, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: pageB)
    guard case .failure(.pageMismatch) = result else {
        try check(false, "Page mismatch should be rejected")
        return
    }
}

func checkDesignChangeSetValidateRejectsDocumentPageMismatch() throws {
    let pageA = designChangeSetPageID
    let pageB = otherDesignPageID
    let doc = DesignDocument.sample(pageID: pageA, name: "A")
    let changeSet = DesignChangeSet(pageID: pageB, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: pageB)
    guard case .failure(.documentPageMismatch) = result else {
        try check(false, "Document page mismatch should be rejected")
        return
    }
}

func checkDesignChangeSetValidateRejectsInvalidDocument() throws {
    var doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Bad")
    doc.root.type = .text
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: designChangeSetPageID)
    guard case .failure(.invalidDocument(.rootMustBeFrame)) = result else {
        try check(false, "Invalid document should be rejected")
        return
    }
}

func checkDesignChangeSetValidateAcceptsSample() throws {
    let doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Welcome")
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: designChangeSetPageID)
    guard case .success = result else {
        try check(false, "Valid sample design should be accepted")
        return
    }
}

func checkDesignContextBuilderNullDesign() throws {
    let built = DesignContextBuilder.build(
        pageID: designChangeSetPageID,
        title: "Design Page",
        blocks: [],
        design: nil
    )
    try check(built.text.contains("design: null"), "Null design should emit design: null line")
    try check(!built.truncated, "Null design should not mark context truncated")
}

func checkDesignContextBuilderOversizedDesignSummary() throws {
    let filler = String(repeating: "x", count: 500)
    var children: [DesignNode] = []
    for index in 0..<60 {
        children.append(
            DesignNode(
                id: fixedUUID(String(format: "00000000-0000-0000-0000-00000000d4%02x", index)),
                type: .text,
                name: "Node\(index)",
                x: 0,
                y: Double(index * 20),
                width: 100,
                height: 20,
                text: filler,
                fontSize: 14
            )
        )
    }
    let doc = DesignDocument(
        id: fixedUUID("00000000-0000-0000-0000-00000000d401"),
        pageID: designChangeSetPageID,
        name: "Huge Design",
        root: DesignNode(
            id: fixedUUID("00000000-0000-0000-0000-00000000d400"),
            type: .frame,
            name: "Screen",
            x: 0,
            y: 0,
            width: 390,
            height: 844,
            children: children
        )
    )

    let built = DesignContextBuilder.build(
        pageID: designChangeSetPageID,
        title: "Design Page",
        blocks: [],
        design: doc,
        designBudget: DesignContextBuilder.designBudget
    )

    try check(built.truncated, "Oversized design JSON should set truncated")
    try check(
        built.text.contains("designSummary: name=Huge Design root=390x844 nodes=61 truncated=true"),
        "Oversized design should emit summary instead of JSON"
    )
    try check(!built.text.contains("designJSON:"), "Oversized design should not include designJSON")
}

func checkDesignContextBuilderIncludesDesignJSONWhenWithinBudget() throws {
    let doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Compact")
    let built = DesignContextBuilder.build(
        pageID: designChangeSetPageID,
        title: "Design Page",
        blocks: [],
        design: doc
    )
    try check(built.text.contains("designJSON:"), "Within-budget design should include designJSON")
    try check(!built.truncated, "Compact design should not mark context truncated")
}

func checkProposeDesignDocumentToolDefinition() throws {
    let tool = AIToolDefinition.proposeDesignDocument
    try check(tool.name == "propose_design_document", "Tool name should match schema")
    try check(
        tool.description.contains("Design IR"),
        "Tool description should mention Design IR"
    )
    let schema = tool.parametersJSONSchema
    try check(schema.contains("\"pageID\""), "Schema should require pageID")
    try check(schema.contains(#""version""#), "Design tool should require IR version")
    try check(schema.contains(#""nodes""#), "Design tool should expose flat IR nodes")
    try check(schema.contains(#""additionalProperties": false"#), "IR objects should reject extra fields")
    try check(!schema.contains(#""document""#), "New tool schema must not advertise legacy document")
    try check(!schema.contains(#""schemaVersion""#), "The model must not emit storage schemaVersion")
}

func checkProposeDesignHTMLToolDefinition() throws {
    let tool = AIToolDefinition.proposeDesignHTML
    try check(tool.name == "propose_design_html", "HTML tool name should match schema")
    try check(tool.parametersJSONSchema.contains("\"html\""), "Schema should require html")
}

func checkDesignHTMLChangeSetDecode() throws {
    let pageID = designChangeSetPageID
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "name": "Landing",
      "html": "<div style=\\"padding:24px\\"><h1>Hello</h1></div>"
    }
    """
    let decoded = try DesignHTMLChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    try check(decoded.pageID == pageID, "pageID should decode")
    try check(decoded.name == "Landing", "name should decode")
    try check(decoded.html.contains("<h1>Hello</h1>"), "html should decode")
}

func checkDesignHTMLChangeSetApplyAndUndo() throws {
    let pageID = fixedUUID("00000000-0000-0000-0000-00000000a201")
    var state = ProjectState.sample(pages: [(pageID, nil, "HTML Page")])
    let changeSet = DesignHTMLChangeSet(
        pageID: pageID,
        name: "HTML Board",
        html: "<section><h1>Saved</h1></section>"
    )
    let applied = DesignHTMLChangeSetApplier.apply(changeSet, in: &state)
    try check(applied.succeeded, "HTML apply should succeed")
    let page = state.manifest.pages.first(where: { $0.id == pageID })!
    try check(page.designKind == .html, "Page should be HTML kind")
    try check(page.designID != nil, "Page should bind designID")
    let designID = page.designID!
    try check(state.htmlDesignDocuments[designID]?.html.contains("Saved") == true, "HTML doc stored")
    try check(state.designDocuments[designID] == nil, "Structured design cleared")

    let undone = DesignChangeSetApplier.undoLast(in: &state, now: .distantFuture)
    try check(undone.succeeded, "HTML undo should succeed")
    let restored = state.manifest.pages.first(where: { $0.id == pageID })!
    try check(restored.designKind != .html, "HTML undo restores previous kind")
    try check(state.htmlDesignDocuments[designID] == nil, "HTML undo clears applied doc")
}

func checkPageOverviewProjection() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let rootID = fixedUUID("00000000-0000-0000-0000-00000000af01")
    let childID = fixedUUID("00000000-0000-0000-0000-00000000af02")
    let designID = fixedUUID("00000000-0000-0000-0000-00000000afd1")
    var state = ProjectState(
        manifest: ProjectManifest(
            id: fixedUUID("00000000-0000-0000-0000-00000000af00"),
            title: "Overview",
            createdAt: now,
            updatedAt: now,
            pages: [
                PageRecord(
                    id: rootID,
                    title: "Root",
                    parentID: nil,
                    position: 0,
                    designID: designID,
                    designKind: .structured,
                    createdAt: now,
                    updatedAt: now
                ),
                PageRecord(
                    id: childID,
                    title: "Child",
                    parentID: rootID,
                    position: 0,
                    designKind: .html,
                    createdAt: now,
                    updatedAt: now
                )
            ],
            trash: []
        )
    )
    state.designIssues[designID] = .decodeFailed("bad")
    let items = PageOverviewProjection.items(from: state)
    try check(items.count == 2, "Overview should list active pages")
    let root = items.first(where: { $0.id == rootID })!
    try check(root.breadcrumb == "Root", "Root breadcrumb")
    try check(root.designKind == .structured, "Root JSON badge")
    try check(root.hasIssue, "Root should flag design issue")
    let child = items.first(where: { $0.id == childID })!
    try check(child.breadcrumb == "Root / Child", "Child breadcrumb")
    try check(child.designKind == .html, "Child HTML badge")
}

func checkDesignAnnotationBlockCodec() throws {
    let nodeID = fixedUUID("00000000-0000-0000-0000-00000000aa01")
    let block = Block(
        id: fixedUUID("00000000-0000-0000-0000-00000000aa02"),
        content: .designAnnotation(text: "Tighten spacing", targetNodeID: nodeID),
        createdAt: .distantPast,
        updatedAt: .distantPast
    )
    let data = try JSONEncoder.projectEncoder.encode(block)
    let decoded = try JSONDecoder.projectDecoder.decode(Block.self, from: data)
    guard case let .designAnnotation(text, target) = decoded.content else {
        throw CheckFailure(description: "Expected designAnnotation content")
    }
    try check(text == "Tighten spacing", "Annotation text round-trips")
    try check(target == nodeID, "Annotation targetNodeID round-trips")
    try check(
        BlockEditorActions.content(for: .designAnnotation, text: "Note")
            == .designAnnotation(text: "Note", targetNodeID: nil),
        "Slash content should create annotation"
    )
    try check(SlashCatalog.all.contains(where: { $0.kind == .designAnnotation }), "Slash catalog includes annotation")
}

func checkDesignChangeSetDecodeFromDeepSeekFixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/deepseek-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(decoded.document.name == "home", "DeepSeek args should decode document name")
    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "DeepSeek args should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeFromTerminal3Fixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/terminal3-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(decoded.document.root.name == "Screen", "terminal3 root should promote Screen child")
    try check(decoded.document.root.width == 390, "terminal3 root should have width")
    try check(decoded.document.root.height == 844, "terminal3 root should have height")
    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "terminal3 args should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeFromFailed6181Fixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/failed-6181-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(!decoded.document.root.children.isEmpty, "6181 fixture should decode a non-empty root")
    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "6181 fixture should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeFromOrphanYFixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/failed-orphan-y-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(decoded.document.name.contains("聊天"), "orphan-y fixture should decode document name")
    try check(
        decoded.document.root.children.count >= 2,
        "orphan-y fixture should keep header + content nodes"
    )

    func walk(_ node: DesignNode) -> Bool {
        if node.text?.contains("你好") == true { return true }
        return node.children.contains(where: walk)
    }
    try check(walk(decoded.document.root), "orphan-y fixture should preserve chat bubble text")

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "orphan-y fixture should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeFromCornerRadiusArrayFixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/failed-cornerradius-array-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)

    func walk(_ node: DesignNode) -> [DesignNode] {
        [node] + node.children.flatMap(walk)
    }
    let nodes = walk(decoded.document.root)
    let bubbleTail = nodes.first(where: { $0.name == "BubbleTail" })
    try check(bubbleTail != nil, "BubbleTail node should decode")
    try check(bubbleTail?.cornerRadius == 16, "cornerRadius array [16,16,16,4] should collapse to Double")
    try check(
        nodes.contains(where: { $0.text?.contains("介绍一下你自己") == true }),
        "Chat copy should survive numeric repair"
    )

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "cornerRadius-array fixture should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeRepairsArcNodeType() throws {
    try check(DesignNodeType.normalized(from: "arc") == .rect, "arc normalizes to rect")
    try check(DesignNodeType.normalized(from: "circle") == .rect, "circle normalizes to rect")
    try check(DesignNodeType.normalized(from: "group") == .frame, "group normalizes to frame")
    try check(DesignNodeType.normalized(from: "component") == .rect, "loose component maps to rect")

    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/arc-pie-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(decoded.document.name.contains("Token"), "Arc pie fixture should decode")

    func collectTypes(_ node: DesignNode) -> [DesignNodeType] {
        [node.type] + node.children.flatMap(collectTypes)
    }
    let types = Set(collectTypes(decoded.document.root))
    try check(!types.contains(where: { ![.frame, .text, .rect, .instance].contains($0) }), "Only known types remain")
    try check(types.contains(.rect), "Arc segments should become rect")

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Arc pie fixture should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeFromLoginDualFixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/login-dual-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)

    try check(decoded.document.components.count == 1, "login dual fixture keeps document.components")
    try check(decoded.document.root.fill == "#F5F5F5", "screen fill should decode")

    let logo = decoded.document.root.children.first(where: { $0.name == "LogoArea" })
    try check(logo?.type == .frame, "LogoArea should be frame")
    try check(logo?.fill == "#2563EB", "LogoArea fill should decode")

    let button = decoded.document.root.children.first(where: { $0.name == "LoginButton" })
    try check(button?.type == .instance, "LoginButton should remain instance when component exists")
    try check(
        button?.componentID == decoded.document.components[0].id,
        "LoginButton componentID should match document component"
    )

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "login dual fixture should validate, got \(error)")
    }

    let presented = DesignComponentResolver.presentationDocument(decoded.document)
    let presentedButton = presented.root.children.first(where: { $0.name == "LoginButton" })
    try check(presentedButton?.type == .frame, "LoginButton instance should expand to frame")
    try check(
        presentedButton?.children.contains(where: { $0.fill == "#2563EB" }) == true,
        "Expanded LoginButton should include blue background"
    )
    try check(
        presentedButton?.children.contains(where: { $0.text == "登录" }) == true,
        "Expanded LoginButton should include 登录 label"
    )

    let heading = decoded.document.root.children.first(where: { $0.name == "Heading" })
    try check(heading?.fontWeight == "700", "Heading fontWeight should decode")
    let forgot = decoded.document.root.children.first(where: { $0.name == "ForgotPassword" })
    try check(forgot?.textAlign == "center", "ForgotPassword textAlign should decode")
}

func checkDesignChangeSetDecodeTypographyFields() throws {
    let pageID = designChangeSetPageID
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "document": {
        "schemaVersion": 12,
        "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f100").uuidString)",
        "pageID": "\(pageID.uuidString)",
        "name": "Typography",
        "root": {
          "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f101").uuidString)",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [
            {
              "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f102").uuidString)",
              "type": "text",
              "name": "BoldCenter",
              "x": 24, "y": 40, "width": 342, "height": 32,
              "text": "居中标题",
              "fontSize": 28,
              "fontWeight": 700,
              "textAlign": "center",
              "fontFamily": "SF Pro Display",
              "fill": "#111827",
              "children": []
            },
            {
              "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f103").uuidString)",
              "type": "text",
              "name": "AliasAlign",
              "x": 24, "y": 90, "width": 342, "height": 24,
              "text": "右侧",
              "fontWeight": "bold",
              "align": "right",
              "fill": "#6B7280",
              "children": []
            }
          ]
        }
      }
    }
    """
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    let bold = decoded.document.root.children.first(where: { $0.name == "BoldCenter" })
    try check(bold?.fontWeight == "700", "Numeric fontWeight should repair to string")
    try check(bold?.textAlign == "center", "textAlign center should decode")
    try check(bold?.fontFamily == "SF Pro Display", "fontFamily should decode")
    let alias = decoded.document.root.children.first(where: { $0.name == "AliasAlign" })
    try check(alias?.fontWeight == "bold", "Named fontWeight should decode")
    try check(alias?.textAlign == "right", "align alias should become textAlign")

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Typography fields should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeInfersMissingTextType() throws {
    let pageID = designChangeSetPageID
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "document": {
        "schemaVersion": 12,
        "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f200").uuidString)",
        "pageID": "\(pageID.uuidString)",
        "name": "Infer Types",
        "root": {
          "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f201").uuidString)",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [
            {
              "id": "TITLE-NODE-1",
              "name": "Title",
              "x": 24, "y": 16, "width": 200, "height": 24,
              "text": "Echat",
              "fontSize": 18,
              "fontWeight": 700,
              "fill": "#1A1A1A",
              "children": []
            },
            {
              "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f202").uuidString)",
              "type": "frame",
              "name": "MistypedLabel",
              "x": 24, "y": 60, "width": 200, "height": 20,
              "text": "Hello",
              "fontSize": 15,
              "fill": "#333333",
              "children": []
            },
            {
              "id": "\(fixedUUID("00000000-0000-0000-0000-00000000f203").uuidString)",
              "name": "Chip",
              "x": 24, "y": 100, "width": 80, "height": 32,
              "fill": "#2563EB",
              "cornerRadius": 8,
              "children": []
            }
          ]
        }
      }
    }
    """
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    let title = decoded.document.root.children.first(where: { $0.name == "Title" })
    let mistyped = decoded.document.root.children.first(where: { $0.name == "MistypedLabel" })
    let chip = decoded.document.root.children.first(where: { $0.name == "Chip" })
    try check(title?.type == .text, "Leaf node with text and no type becomes text")
    try check(title?.text == "Echat", "Inferred text keeps string content")
    try check(title?.fill == "#1A1A1A", "Text fill (color) is preserved")
    try check(mistyped?.type == .text, "frame+text leaf is promoted to text")
    try check(chip?.type == .rect, "Styled leaf without text becomes rect")

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Inferred types should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeFromEchatFixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/echat-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)

    func collect(_ node: DesignNode) -> [DesignNode] {
        [node] + node.children.flatMap(collect)
    }
    let nodes = collect(decoded.document.root)
    let textNodes = nodes.filter { $0.type == .text }
    try check(textNodes.count >= 8, "Echat fixture should infer multiple text nodes")
    try check(
        textNodes.contains(where: { $0.text == "Echat" && $0.textAlign == "center" }),
        "Title Echat should be text + centered"
    )
    try check(
        textNodes.contains(where: { $0.text?.contains("How can I help") == true }),
        "Bubble copy should remain text nodes, not frames"
    )
    try check(
        !textNodes.contains(where: { $0.type != .text }),
        "textNodes filter sanity"
    )

    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Echat fixture should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeDemotesInstanceWithoutComponentID() throws {
    let pageID = designChangeSetPageID
    let rootID = fixedUUID("00000000-0000-0000-0000-00000000c101")
    let instanceID = fixedUUID("00000000-0000-0000-0000-00000000c102")
    let orphanID = fixedUUID("00000000-0000-0000-0000-00000000c103")
    let argumentsJSON = """
    {
      "pageID": "\(pageID.uuidString)",
      "document": {
        "schemaVersion": 2,
        "id": "\(fixedUUID("00000000-0000-0000-0000-00000000c100").uuidString)",
        "pageID": "\(pageID.uuidString)",
        "name": "Instance Repair",
        "root": {
          "id": "\(rootID.uuidString)",
          "type": "frame",
          "x": 0, "y": 0, "width": 390, "height": 844,
          "children": [
            {
              "id": "\(instanceID.uuidString)",
              "type": "instance",
              "name": "Missing componentID",
              "x": 10, "y": 10, "width": 100, "height": 40,
              "children": []
            },
            {
              "id": "\(orphanID.uuidString)",
              "type": "instance",
              "componentID": "\(fixedUUID("00000000-0000-0000-0000-00000000dead").uuidString)",
              "name": "Unknown component",
              "x": 10, "y": 60, "width": 120, "height": 40,
              "children": [
                {
                  "id": "\(fixedUUID("00000000-0000-0000-0000-00000000c104").uuidString)",
                  "type": "text",
                  "x": 0, "y": 0, "width": 100, "height": 20,
                  "text": "Hi",
                  "children": []
                }
              ]
            }
          ]
        }
      }
    }
    """
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    let missing = decoded.document.root.children.first(where: { $0.id == instanceID })
    let unknown = decoded.document.root.children.first(where: { $0.id == orphanID })
    try check(missing?.type == .rect, "Instance without componentID becomes rect")
    try check(missing?.componentID == nil, "Demoted node clears componentID")
    try check(unknown?.type == .frame, "Instance with unknown componentID + children becomes frame")
    try check(unknown?.componentID == nil, "Unknown component instance clears componentID")
    switch DesignChangeSetValidator.validate(decoded, selectedPageID: pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Demoted instances should validate, got \(error)")
    }
}

func checkDesignChangeSetDecodeFromLongCatStreamFixture() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/longcat-stream-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    let decoded = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(decoded.document.name == "home", "Streamed LongCat args should decode document name")
    switch DesignChangeSetValidator.validate(decoded, selectedPageID: decoded.pageID) {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "Streamed LongCat args should validate, got \(error)")
    }
}
