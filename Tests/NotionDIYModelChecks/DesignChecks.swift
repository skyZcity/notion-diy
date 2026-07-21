import CoreGraphics
import Foundation
import NotionDIYCore

private let designPageID = fixedUUID("00000000-0000-0000-0000-00000000d101")
private let designDocID = fixedUUID("00000000-0000-0000-0000-00000000d102")
private let rootNodeID = fixedUUID("00000000-0000-0000-0000-00000000d103")
private let titleNodeID = fixedUUID("00000000-0000-0000-0000-00000000d104")
private let buttonNodeID = fixedUUID("00000000-0000-0000-0000-00000000d105")
private let linkedPageID = fixedUUID("00000000-0000-0000-0000-00000000d106")

func runDesignChecks() throws {
    try checkDesignEncodeDecodeRoundTrip()
    try checkValidateRejectsNonFrameRoot()
    try checkDecodeRejectsUnknownNodeType()
    try checkValidateRejectsDuplicateIDs()
    try checkSampleValidates()
    try checkDesignV1DecodeWithoutLinkURL()
    try checkDesignV2DecodeWithoutLinkPageID()
    try checkDesignLinkURLRoundTrip()
    try checkDesignLinkPageIDRoundTrip()
    try checkDesignLinkPageIDPriorityNote()
    try checkDesignEffectiveLinkURL()
    try checkSampleButtonHasLinkURL()
    try checkDesignTokenResolve()
    try checkDesignComponentExpand()
    try checkDesignComponentVariantExpand()
    try checkDesignNumberTokenResolve()
    try checkDesignHoverFillResolve()
    try checkDesignPressFillResolve()
    try checkDesignTransitionMs()
    try checkDesignOpacityAndStroke()
    try checkDesignResponsiveOverrides()
    try checkDesignNodeFindAndReplace()
    try checkDesignInspectorRendererBridge()
    try checkDesignInspectorExtendedFieldsReplace()
    checkDesignPreviewDeviceSizes()
    checkDesignPreviewFitScaleContain()
}

func checkDesignPreviewDeviceSizes() {
    precondition(DesignPreviewDevice.phone.size == CGSize(width: 390, height: 844))
    precondition(DesignPreviewDevice.tablet.size == CGSize(width: 768, height: 1024))
    precondition(DesignPreviewDevice.desktop.size == CGSize(width: 1280, height: 800))
    precondition(DesignPreviewDevice.allCases.count == 3)
}

func checkDesignPreviewFitScaleContain() {
    precondition(DesignPreviewFit.scale(
        contentWidth: 390, contentHeight: 844,
        viewportWidth: 390, viewportHeight: 844
    ) == 1)

    precondition(DesignPreviewFit.scale(
        contentWidth: 390, contentHeight: 844,
        viewportWidth: 195, viewportHeight: 422
    ) == 0.5)

    precondition(DesignPreviewFit.scale(
        contentWidth: 0, contentHeight: 100,
        viewportWidth: 390, viewportHeight: 844
    ) == 1)
}

private func validDesignDocument() -> DesignDocument {
    DesignDocument(
        id: designDocID,
        pageID: designPageID,
        name: "Home",
        root: DesignNode(
            id: rootNodeID,
            type: .frame,
            name: "Screen",
            x: 0,
            y: 0,
            width: 390,
            height: 844,
            fill: "#F5F5F5",
            children: [
                DesignNode(
                    id: titleNodeID,
                    type: .text,
                    name: "Title",
                    x: 24,
                    y: 80,
                    width: 342,
                    height: 40,
                    text: "Home",
                    fontSize: 28
                ),
                DesignNode(
                    id: buttonNodeID,
                    type: .rect,
                    name: "Button",
                    x: 24,
                    y: 200,
                    width: 342,
                    height: 48,
                    fill: "#2563EB",
                    cornerRadius: 8
                )
            ]
        )
    )
}

func checkDesignEncodeDecodeRoundTrip() throws {
    let original = validDesignDocument()
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(DesignDocument.self, from: data)
    try check(decoded == original, "DesignDocument should survive a JSON round trip")
    guard case .success = decoded.validate() else {
        try check(false, "Round-tripped design should validate")
        return
    }
}

func checkValidateRejectsNonFrameRoot() throws {
    var document = validDesignDocument()
    document.root.type = .text
    guard case .failure(.rootMustBeFrame) = document.validate() else {
        try check(false, "Non-frame root should be rejected")
        return
    }
}

func checkDecodeRejectsUnknownNodeType() throws {
    let json = """
    {
      "schemaVersion": 1,
      "id": "00000000-0000-0000-0000-00000000d102",
      "pageID": "00000000-0000-0000-0000-00000000d101",
      "name": "Home",
      "root": {
        "id": "00000000-0000-0000-0000-00000000d103",
        "type": "ellipse",
        "x": 0,
        "y": 0,
        "width": 390,
        "height": 844,
        "children": []
      }
    }
    """
    let data = Data(json.utf8)
    do {
        _ = try JSONDecoder().decode(DesignDocument.self, from: data)
        try check(false, "Unknown node type should fail JSON decode")
    } catch {
        // Expected: Codable rejects unknown enum raw values.
    }
}

func checkValidateRejectsDuplicateIDs() throws {
    let duplicateID = fixedUUID("00000000-0000-0000-0000-00000000d199")
    let document = DesignDocument(
        id: designDocID,
        pageID: designPageID,
        name: "Home",
        root: DesignNode(
            id: rootNodeID,
            type: .frame,
            x: 0,
            y: 0,
            width: 390,
            height: 844,
            children: [
                DesignNode(
                    id: duplicateID,
                    type: .text,
                    x: 0,
                    y: 0,
                    width: 100,
                    height: 20,
                    text: "A"
                ),
                DesignNode(
                    id: duplicateID,
                    type: .rect,
                    x: 0,
                    y: 40,
                    width: 100,
                    height: 40,
                    fill: "#2563EB"
                )
            ]
        )
    )
    guard case .failure(.duplicateID(duplicateID)) = document.validate() else {
        try check(false, "Duplicate node IDs should be rejected")
        return
    }
}

func checkSampleValidates() throws {
    let sample = DesignDocument.sample(pageID: designPageID, name: "Welcome")
    try check(sample.root.type == .frame, "Sample root should be a frame")
    try check(sample.root.width == 390 && sample.root.height == 844, "Sample frame should be 390x844")
    try check(sample.root.children.contains { $0.type == .text }, "Sample should include a text node")
    try check(sample.root.children.contains { $0.type == .instance }, "Sample should include an instance node")
    try check(sample.components.contains { $0.name == "PrimaryButton" }, "Sample should include PrimaryButton")
    try check(sample.schemaVersion == DesignDocument.currentSchemaVersion, "Sample should use current schema")
    guard case .success = sample.validate() else {
        try check(false, "Sample design should validate")
        return
    }
}

func checkDesignV1DecodeWithoutLinkURL() throws {
    let json = """
    {
      "schemaVersion": 1,
      "id": "00000000-0000-0000-0000-00000000d102",
      "pageID": "00000000-0000-0000-0000-00000000d101",
      "name": "Home",
      "root": {
        "id": "00000000-0000-0000-0000-00000000d103",
        "type": "frame",
        "x": 0,
        "y": 0,
        "width": 390,
        "height": 844,
        "children": [
          {
            "id": "00000000-0000-0000-0000-00000000d105",
            "type": "rect",
            "x": 0,
            "y": 0,
            "width": 100,
            "height": 40,
            "fill": "#2563EB",
            "children": []
          }
        ]
      }
    }
    """
    let data = Data(json.utf8)
    let decoded = try JSONDecoder().decode(DesignDocument.self, from: data)
    try check(decoded.schemaVersion == 1, "V1 JSON should decode with schemaVersion 1")
    let button = decoded.root.children.first
    try check(button?.linkURL == nil, "V1 node without linkURL should decode as nil")
    try check(button?.linkPageID == nil, "V1 node without linkPageID should decode as nil")
    guard case .success = decoded.validate() else {
        try check(false, "V1 design without linkURL should validate")
        return
    }
}

func checkDesignV2DecodeWithoutLinkPageID() throws {
    let json = """
    {
      "schemaVersion": 2,
      "id": "00000000-0000-0000-0000-00000000d102",
      "pageID": "00000000-0000-0000-0000-00000000d101",
      "name": "Home",
      "root": {
        "id": "00000000-0000-0000-0000-00000000d103",
        "type": "frame",
        "x": 0,
        "y": 0,
        "width": 390,
        "height": 844,
        "children": [
          {
            "id": "00000000-0000-0000-0000-00000000d105",
            "type": "rect",
            "x": 0,
            "y": 0,
            "width": 100,
            "height": 40,
            "fill": "#2563EB",
            "linkURL": "https://example.com",
            "children": []
          }
        ]
      }
    }
    """
    let data = Data(json.utf8)
    let decoded = try JSONDecoder().decode(DesignDocument.self, from: data)
    try check(decoded.schemaVersion == 2, "V2 JSON should decode with schemaVersion 2")
    let button = decoded.root.children.first
    try check(button?.linkURL == "https://example.com", "V2 linkURL should decode")
    try check(button?.linkPageID == nil, "V2 node without linkPageID should decode as nil")
    guard case .success = decoded.validate() else {
        try check(false, "V2 design without linkPageID should validate")
        return
    }
}

func checkDesignLinkPageIDRoundTrip() throws {
    var document = validDesignDocument()
    document.schemaVersion = DesignDocument.currentSchemaVersion
    if let index = document.root.children.firstIndex(where: { $0.type == .rect }) {
        document.root.children[index].linkPageID = linkedPageID
    }
    let data = try JSONEncoder().encode(document)
    let decoded = try JSONDecoder().decode(DesignDocument.self, from: data)
    let button = decoded.root.children.first { $0.type == .rect }
    try check(button?.linkPageID == linkedPageID, "linkPageID should round-trip through JSON")
}

func checkDesignLinkPageIDPriorityNote() throws {
    var node = DesignNode(
        id: buttonNodeID,
        type: .rect,
        x: 0,
        y: 0,
        width: 100,
        height: 40
    )
    node.linkPageID = linkedPageID
    node.linkURL = "https://example.com"
    // Model stores both fields; renderer.js prefers linkPageID over linkURL for clicks.
    try check(node.linkPageID == linkedPageID, "linkPageID should be stored when set with linkURL")
    try check(node.linkURL == "https://example.com", "linkURL should remain when linkPageID is also set")
}

func checkDesignLinkURLRoundTrip() throws {
    var document = validDesignDocument()
    document.schemaVersion = DesignDocument.currentSchemaVersion
    if let index = document.root.children.firstIndex(where: { $0.type == .rect }) {
        document.root.children[index].linkURL = "https://example.com/page"
    }
    let data = try JSONEncoder().encode(document)
    let decoded = try JSONDecoder().decode(DesignDocument.self, from: data)
    let button = decoded.root.children.first { $0.type == .rect }
    try check(button?.linkURL == "https://example.com/page", "linkURL should round-trip through JSON")
    try check(button?.effectiveLinkURL == "https://example.com/page", "effectiveLinkURL should match http link")
}

func checkDesignEffectiveLinkURL() throws {
    var node = DesignNode(
        id: buttonNodeID,
        type: .rect,
        x: 0,
        y: 0,
        width: 100,
        height: 40
    )
    node.linkURL = "  https://example.com  "
    try check(node.effectiveLinkURL == "https://example.com", "Should trim and accept https")

    node.linkURL = "#section"
    try check(node.effectiveLinkURL == "#section", "Should accept hash anchor")

    node.linkURL = "javascript:alert(1)"
    try check(node.effectiveLinkURL == nil, "Should reject javascript: URLs")

    node.linkURL = "ftp://example.com"
    try check(node.effectiveLinkURL == nil, "Should reject non-http schemes")

    node.linkURL = "   "
    try check(node.effectiveLinkURL == nil, "Whitespace-only linkURL should be nil")
}

func checkSampleButtonHasLinkURL() throws {
    let sample = DesignDocument.sample(pageID: designPageID, name: "Welcome")
    let button = sample.root.children.first { $0.type == .instance && $0.name == "Button" }
    try check(button?.linkURL == "https://example.com", "Sample button instance should include example link")
    try check(button?.effectiveLinkURL == "https://example.com", "Sample button link should be effective")
    try check(button?.componentID != nil, "Sample button should reference a component")
    try check(sample.components.contains { $0.name == "PrimaryButton" }, "Sample should define PrimaryButton")
    try check(
        sample.components.first(where: { $0.name == "PrimaryButton" })?.variants.contains { $0.name == "Destructive" } == true,
        "Sample PrimaryButton should include Destructive variant"
    )
    try check(sample.tokens.contains { $0.name == "accent" }, "Sample should define accent token")
}

func checkDesignTokenResolve() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Tokens")
    let resolved = DesignComponentResolver.presentationDocument(document)
    try check(resolved.root.fill == "#F5F5F5", "surface token should resolve")
    let button = resolved.root.children.first { $0.name == "Button" }
    try check(button?.type == .frame, "instance should expand to frame")
    try check(button?.linkURL == "https://example.com", "instance link should transfer")
    let background = button?.children.first { $0.name == "Background" }
    try check(background?.fill == "#2563EB", "accent token inside component should resolve")
    try check(document.root.fill == "$surface", "source document keeps token refs")

    let missing = DesignTokenResolver.resolveColor("$missing", tokens: document.tokens)
    try check(missing == "$missing", "unknown token leaves reference")

    var dup = document
    dup.tokens.append(DesignToken(name: "accent", color: "#000000"))
    switch dup.validate() {
    case .success:
        throw CheckFailure(description: "duplicate token names should fail")
    case .failure(let error):
        try check(error == .duplicateTokenName("accent"), "expected duplicateTokenName")
    }
}

func checkDesignComponentExpand() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Components")
    switch document.validate() {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "sample should validate: \(error)")
    }

    let expanded = DesignComponentResolver.resolvedDocument(document)
    let button = expanded.root.children.first { $0.name == "Button" }
    try check(button?.type == .frame, "expanded button should be frame")
    try check(button?.children.contains { $0.name == "Background" } == true, "expanded button keeps children")
    try check(document.root.children.contains { $0.type == .instance }, "source keeps instance")

    var unknown = document
    unknown.root.children.append(
        DesignNode(
            id: UUID(),
            type: .instance,
            name: "Missing",
            x: 0,
            y: 0,
            width: 10,
            height: 10,
            componentID: UUID()
        )
    )
    switch unknown.validate() {
    case .success:
        throw CheckFailure(description: "unknown component should fail validation")
    case .failure(let error):
        guard case .unknownComponent = error else {
            throw CheckFailure(description: "expected unknownComponent, got \(error)")
        }
    }

    var cyclic = document
    let aID = UUID()
    let bID = UUID()
    cyclic.components = [
        DesignComponent(
            id: aID,
            name: "A",
            root: DesignNode(
                id: UUID(),
                type: .frame,
                name: "A",
                x: 0,
                y: 0,
                width: 10,
                height: 10,
                children: [
                    DesignNode(
                        id: UUID(),
                        type: .instance,
                        name: "toB",
                        x: 0,
                        y: 0,
                        width: 10,
                        height: 10,
                        componentID: bID
                    )
                ]
            )
        ),
        DesignComponent(
            id: bID,
            name: "B",
            root: DesignNode(
                id: UUID(),
                type: .frame,
                name: "B",
                x: 0,
                y: 0,
                width: 10,
                height: 10,
                children: [
                    DesignNode(
                        id: UUID(),
                        type: .instance,
                        name: "toA",
                        x: 0,
                        y: 0,
                        width: 10,
                        height: 10,
                        componentID: aID
                    )
                ]
            )
        )
    ]
    cyclic.root.children = []
    switch cyclic.validate() {
    case .success:
        throw CheckFailure(description: "component cycle should fail validation")
    case .failure(let error):
        guard case .componentCycle = error else {
            throw CheckFailure(description: "expected componentCycle, got \(error)")
        }
    }
}

func checkDesignComponentVariantExpand() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Variants")
    let destructive = document.root.children.first { $0.name == "DestructiveButton" }
    try check(destructive?.variantID != nil, "sample destructive instance should set variantID")

    let presented = DesignComponentResolver.presentationDocument(document)
    let defaultButton = presented.root.children.first { $0.name == "Button" }
    let destructiveButton = presented.root.children.first { $0.name == "DestructiveButton" }
    try check(
        defaultButton?.children.first { $0.name == "Background" }?.fill == "#2563EB",
        "default variant uses accent"
    )
    try check(
        destructiveButton?.children.first { $0.name == "Background" }?.fill == "#DC2626",
        "destructive variant uses danger"
    )
    try check(
        destructiveButton?.children.first { $0.name == "Label" }?.text == "Delete",
        "destructive variant label"
    )

    var unknownVariant = document
    if let index = unknownVariant.root.children.firstIndex(where: { $0.name == "DestructiveButton" }) {
        unknownVariant.root.children[index].variantID = UUID()
    }
    switch unknownVariant.validate() {
    case .success:
        throw CheckFailure(description: "unknown variant should fail validation")
    case .failure(let error):
        guard case .unknownVariant = error else {
            throw CheckFailure(description: "expected unknownVariant, got \(error)")
        }
    }

    var dupVariant = document
    if let componentIndex = dupVariant.components.firstIndex(where: { $0.name == "PrimaryButton" }),
       let first = dupVariant.components[componentIndex].variants.first
    {
        dupVariant.components[componentIndex].variants.append(
            DesignComponentVariant(
                name: first.name,
                root: DesignNode(
                    id: UUID(),
                    type: .frame,
                    name: "Dup",
                    x: 0,
                    y: 0,
                    width: 10,
                    height: 10
                )
            )
        )
    }
    switch dupVariant.validate() {
    case .success:
        throw CheckFailure(description: "duplicate variant names should fail")
    case .failure(let error):
        try check(error == .duplicateVariantName("Destructive"), "expected duplicateVariantName")
    }
}

func checkDesignNumberTokenResolve() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Numbers")
    try check(document.numberTokens.contains { $0.name == "space.md" }, "sample has space.md")
    let presented = DesignComponentResolver.presentationDocument(document)
    let title = presented.root.children.first { $0.name == "Title" }
    try check(title?.fontSize == 28, "font.lg resolves on title")
    try check(title?.x == 16, "space.md resolves on title x")
    try check(title?.fontSizeToken == nil, "number token refs cleared after resolve")

    let button = presented.root.children.first { $0.name == "Button" }
    try check(button?.width == 342, "button.width resolves on instance")
    let background = button?.children.first { $0.name == "Background" }
    try check(background?.cornerRadius == 8, "radius.md resolves inside component")

    var dup = document
    dup.numberTokens.append(DesignNumberToken(name: "space.md", value: 1))
    switch dup.validate() {
    case .success:
        throw CheckFailure(description: "duplicate number token names should fail")
    case .failure(let error):
        try check(error == .duplicateNumberTokenName("space.md"), "expected duplicateNumberTokenName")
    }
}

func checkDesignHoverFillResolve() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Hover")
    let presented = DesignComponentResolver.presentationDocument(document)
    let background = presented.root.children
        .first { $0.name == "Button" }?
        .children.first { $0.name == "Background" }
    try check(background?.fill == "#2563EB", "default fill resolves")
    try check(background?.hoverFill == "#1D4ED8", "hoverFill token resolves")

    let rendererPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Sources/NotionDIY/Resources/DesignRenderer/renderer.js")
    let rendererJS = try String(contentsOf: rendererPath, encoding: .utf8)
    try check(rendererJS.contains("applyInteractiveFill"), "renderer should implement interactive fill")
    try check(rendererJS.contains("hoverFill"), "renderer should read hoverFill")
}

func checkDesignPressFillResolve() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Press")
    let presented = DesignComponentResolver.presentationDocument(document)
    let background = presented.root.children
        .first { $0.name == "Button" }?
        .children.first { $0.name == "Background" }
    try check(background?.pressFill == "#1E40AF", "pressFill token resolves")

    let rendererPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Sources/NotionDIY/Resources/DesignRenderer/renderer.js")
    let rendererJS = try String(contentsOf: rendererPath, encoding: .utf8)
    try check(rendererJS.contains("pressFill"), "renderer should read pressFill")
    try check(rendererJS.contains("mousedown"), "renderer should handle mousedown for press")
}

func checkDesignTransitionMs() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Transition")
    let background = document.root.children
        .first { $0.type == .instance && $0.name == "Button" }
    // Source instance may not carry transitionMs; component tree does.
    let componentBackground = document.components
        .first { $0.name == "PrimaryButton" }?
        .root.children.first { $0.name == "Background" }
    try check(componentBackground?.transitionMs == 200, "sample button uses 200ms transition")

    let presented = DesignComponentResolver.presentationDocument(document)
    let resolvedBackground = presented.root.children
        .first { $0.name == "Button" }?
        .children.first { $0.name == "Background" }
    try check(resolvedBackground?.transitionMs == 200, "transitionMs survives presentation resolve")

    let rendererPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Sources/NotionDIY/Resources/DesignRenderer/renderer.js")
    let rendererJS = try String(contentsOf: rendererPath, encoding: .utf8)
    try check(rendererJS.contains("transitionMs"), "renderer should read transitionMs")
    _ = background
}

func checkDesignOpacityAndStroke() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Stroke")
    try check(document.schemaVersion == 12, "sample schema should be v12")

    let componentBackground = document.components
        .first { $0.name == "PrimaryButton" }?
        .root.children.first { $0.name == "Background" }
    try check(componentBackground?.opacity == 1, "sample button background opacity")
    try check(componentBackground?.stroke == "#FFFFFF", "sample button stroke")
    try check(componentBackground?.strokeWidth == 1, "sample button strokeWidth")

    let phoneHint = document.root.children.first { $0.name == "PhoneOnlyHint" }
    try check(phoneHint?.opacity == 0.85, "phone hint opacity")

    let presented = DesignComponentResolver.presentationDocument(document)
    let resolvedBackground = presented.root.children
        .first { $0.name == "Button" }?
        .children.first { $0.name == "Background" }
    try check(resolvedBackground?.stroke == "#FFFFFF", "stroke survives presentation resolve")
    try check(resolvedBackground?.opacity == 1, "opacity survives presentation resolve")

    let hintPresented = presented.root.children.first { $0.name == "PhoneOnlyHint" }
    try check(hintPresented?.opacity == 0.85, "hint opacity survives presentation")

    let rendererPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Sources/NotionDIY/Resources/DesignRenderer/renderer.js")
    let rendererJS = try String(contentsOf: rendererPath, encoding: .utf8)
    try check(rendererJS.contains("applyOpacityAndStroke"), "renderer should implement opacity/stroke")
    try check(rendererJS.contains("strokeWidth"), "renderer should read strokeWidth")

    let swift = DesignSwiftUIGenerator.generate(document: document, device: .phone)
    try check(swift.contains(".opacity("), "SwiftUI generator emits opacity")
    try check(swift.contains(".stroke("), "SwiftUI generator emits stroke")

    let react = DesignReactGenerator.generate(document: document, device: .phone)
    try check(react.contains("opacity:"), "React generator emits opacity")
    try check(react.contains("borderColor:"), "React generator emits stroke")
}

func checkDesignResponsiveOverrides() throws {
    let document = DesignDocument.sample(pageID: designPageID, name: "Responsive")
    try check(
        document.root.children.contains { $0.name == "PhoneOnlyHint" },
        "sample includes phone-only hint"
    )

    let phone = DesignComponentResolver.presentationDocument(document, device: .phone)
    try check(phone.root.children.contains { $0.name == "PhoneOnlyHint" }, "hint visible on phone")
    let phoneTitle = phone.root.children.first { $0.name == "Title" }
    try check(phoneTitle?.fontSize == 28, "phone title uses font.lg token")

    let tablet = DesignComponentResolver.presentationDocument(document, device: .tablet)
    try check(!tablet.root.children.contains { $0.name == "PhoneOnlyHint" }, "hint hidden on tablet")
    let tabletTitle = tablet.root.children.first { $0.name == "Title" }
    try check(tabletTitle?.y == 120, "tablet title y override")
    try check(tabletTitle?.fontSize == 36, "tablet title fontSize override beats token")

    let desktop = DesignComponentResolver.presentationDocument(document, device: .desktop)
    let desktopTitle = desktop.root.children.first { $0.name == "Title" }
    try check(desktopTitle?.width == 480, "desktop title width override")
    try check(desktopTitle?.fontSize == 40, "desktop title fontSize override")
}

func checkDesignNodeFindAndReplace() throws {
    var document = validDesignDocument()
    let titleID = titleNodeID
    try check(document.node(id: titleID)?.text == "Home", "findNode should locate title")
    try check(document.node(id: UUID()) == nil, "missing node should return nil")

    let updated = DesignDocument.replaceNode(id: titleID, in: &document.root) { node in
        node.text = "Updated"
        node.x = 40
    }
    try check(updated, "replaceNode should succeed for existing id")
    try check(document.node(id: titleID)?.text == "Updated", "replaceNode should mutate text")
    try check(document.node(id: titleID)?.x == 40, "replaceNode should mutate x")

    var missing = document
    let failed = DesignDocument.replaceNode(id: UUID(), in: &missing.root) { _ in }
    try check(!failed, "replaceNode should fail for unknown id")
}

func checkDesignInspectorRendererBridge() throws {
    let rendererPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Sources/NotionDIY/Resources/DesignRenderer/renderer.js")
    let rendererJS = try String(contentsOf: rendererPath, encoding: .utf8)
    try check(rendererJS.contains("selectNode"), "renderer should post selectNode")
    try check(rendererJS.contains("setSelectedNode"), "renderer should expose setSelectedNode")
    try check(rendererJS.contains("data-node-id"), "renderer should tag nodes for selection")
    try check(rendererJS.contains("event.altKey"), "renderer should allow Option+click to select linked nodes")

    let sample = DesignDocument.sample(pageID: designPageID, name: "Inspector")
    let presented = DesignComponentResolver.presentationDocument(sample)
    let button = presented.root.children.first { $0.name == "Button" }
    let sourceButton = sample.root.children.first { $0.name == "Button" }
    try check(button?.id == sourceButton?.id, "expanded instance root should keep instance id")

    try check(rendererJS.contains("setInteractionMode"), "renderer should expose setInteractionMode")
    try check(rendererJS.contains("moveNode"), "renderer should post moveNode")
    try check(rendererJS.contains("interactionMode"), "renderer should track interactionMode")
    try check(
        rendererJS.contains("let interactionMode = \"play\"")
            || rendererJS.contains("var interactionMode = \"play\""),
        "renderer should default to play interaction mode for exports"
    )
    try check(
        rendererJS.contains("if (next === interactionMode) return"),
        "setInteractionMode should no-op when mode is unchanged"
    )
    try check(
        rendererJS.contains("function onPointerCancel")
            && rendererJS.contains("pointercancel\", onPointerCancel"),
        "pointercancel should abort drag without posting moveNode"
    )
    try check(
        rendererJS.contains("var movedAtRelease = Math.abs(finalDX) >= 2 || Math.abs(finalDY) >= 2")
            && rendererJS.contains("if (!movedAtRelease) return"),
        "renderer should decide move posting from final pointer displacement"
    )
}

func checkDesignInspectorExtendedFieldsReplace() throws {
    var document = validDesignDocument()
    let buttonID = buttonNodeID
    let titleID = titleNodeID

    let okButton = DesignDocument.replaceNode(id: buttonID, in: &document.root) { node in
        node.cornerRadius = 12
        node.hoverFill = "$accent"
        node.pressFill = "#1D4ED8"
        node.transitionMs = 200
        node.linkURL = "https://example.com"
        node.linkPageID = designPageID
        node.x = 40
        node.y = 220
    }
    try check(okButton, "replaceNode should update button style/link/position")
    let button = document.node(id: buttonID)
    try check(button?.cornerRadius == 12, "cornerRadius should write back")
    try check(button?.hoverFill == "$accent", "hoverFill should write back")
    try check(button?.pressFill == "#1D4ED8", "pressFill should write back")
    try check(button?.transitionMs == 200, "transitionMs should write back")
    try check(button?.linkURL == "https://example.com", "linkURL should write back")
    try check(button?.linkPageID == designPageID, "linkPageID should write back")
    try check(button?.x == 40 && button?.y == 220, "move should write x/y")

    let okTitle = DesignDocument.replaceNode(id: titleID, in: &document.root) { node in
        node.fontSize = 32
    }
    try check(okTitle, "replaceNode should update fontSize")
    try check(document.node(id: titleID)?.fontSize == 32, "fontSize should write back")

    try check(
        DesignPreviewInteractionMode.allCases.map(\.rawValue) == ["edit", "play"],
        "interaction modes should be edit and play"
    )
}
