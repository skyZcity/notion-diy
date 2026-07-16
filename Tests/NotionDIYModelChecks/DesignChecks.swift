import CoreGraphics
import Foundation
import NotionDIYCore

private let designPageID = fixedUUID("00000000-0000-0000-0000-00000000d101")
private let designDocID = fixedUUID("00000000-0000-0000-0000-00000000d102")
private let rootNodeID = fixedUUID("00000000-0000-0000-0000-00000000d103")
private let titleNodeID = fixedUUID("00000000-0000-0000-0000-00000000d104")
private let buttonNodeID = fixedUUID("00000000-0000-0000-0000-00000000d105")

func runDesignChecks() throws {
    try checkDesignEncodeDecodeRoundTrip()
    try checkValidateRejectsNonFrameRoot()
    try checkDecodeRejectsUnknownNodeType()
    try checkValidateRejectsDuplicateIDs()
    try checkSampleValidates()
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
    try check(sample.root.children.contains { $0.type == .rect }, "Sample should include a rect node")
    guard case .success = sample.validate() else {
        try check(false, "Sample design should validate")
        return
    }
}
