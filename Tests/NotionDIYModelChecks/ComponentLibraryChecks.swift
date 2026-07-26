import Foundation
import NotionDIYCore

private let libraryPageID = fixedUUID("00000000-0000-0000-0000-00000000c160")
private let libraryComponentID = fixedUUID("00000000-0000-0000-0000-00000000c161")

func runComponentLibraryChecks() throws {
    try checkComponentLibraryDocumentValidate()
    try checkMergedComponentsPreferDocument()
    try checkLibraryInstanceResolvesAndValidates()
    try checkEditableSourceNodeIDMapsPresentationChildrenToInstance()
    try checkComponentLibraryPackageRoundTrip()
}

func checkComponentLibraryDocumentValidate() throws {
    let root = DesignNode(
        id: UUID(),
        type: .frame,
        name: "Root",
        x: 0,
        y: 0,
        width: 100,
        height: 40
    )
    let doc = DesignComponentDocument(id: libraryComponentID, name: "SharedButton", root: root)
    guard case .success = doc.validate() else {
        throw CheckFailure(description: "valid component library document should succeed")
    }
    try check(doc.asComponent.id == libraryComponentID, "asComponent keeps id")
    try check(doc.asComponent.name == "SharedButton", "asComponent keeps name")

    var empty = doc
    empty.name = "  "
    guard case .failure(.emptyName) = empty.validate() else {
        throw CheckFailure(description: "empty name should fail")
    }
}

func checkMergedComponentsPreferDocument() throws {
    let libraryRoot = DesignNode(
        id: UUID(), type: .frame, name: "Lib", x: 0, y: 0, width: 10, height: 10
    )
    let docRoot = DesignNode(
        id: UUID(), type: .frame, name: "Doc", x: 0, y: 0, width: 20, height: 20
    )
    let id = libraryComponentID
    let library = [DesignComponent(id: id, name: "FromLibrary", root: libraryRoot)]
    let local = [DesignComponent(id: id, name: "FromDocument", root: docRoot)]
    let merged = DesignComponentResolver.mergedComponents(
        documentComponents: local,
        library: library
    )
    try check(merged.count == 1, "same id merges to one")
    try check(merged.first?.name == "FromDocument", "document wins over library")
}

func checkLibraryInstanceResolvesAndValidates() throws {
    let buttonRoot = DesignNode(
        id: UUID(),
        type: .frame,
        name: "SharedButton",
        x: 0,
        y: 0,
        width: 120,
        height: 40,
        children: [
            DesignNode(
                id: UUID(),
                type: .text,
                name: "Label",
                x: 8,
                y: 8,
                width: 104,
                height: 24,
                text: "Shared",
                fill: "#FFFFFF"
            )
        ]
    )
    let libraryComponent = DesignComponent(
        id: libraryComponentID,
        name: "SharedButton",
        root: buttonRoot
    )

    let instance = DesignNode(
        id: UUID(),
        type: .instance,
        name: "SharedButton",
        x: 24,
        y: 24,
        width: 120,
        height: 40,
        componentID: libraryComponentID
    )
    let document = DesignDocument(
        id: UUID(),
        pageID: libraryPageID,
        name: "Uses Library",
        root: DesignNode(
            id: UUID(),
            type: .frame,
            name: "Screen",
            x: 0,
            y: 0,
            width: 390,
            height: 844,
            children: [instance]
        )
    )

    guard case .failure(.unknownComponent) = document.validate() else {
        throw CheckFailure(description: "without library, instance should be unknown")
    }
    guard case .success = document.validate(library: [libraryComponent]) else {
        throw CheckFailure(description: "with library, instance should validate")
    }

    let presented = DesignComponentResolver.presentationDocument(
        document,
        library: [libraryComponent]
    )
    let expanded = presented.root.children.first
    try check(expanded?.type == .frame, "library instance expands to frame")
    try check(
        expanded?.children.contains(where: { $0.text == "Shared" }) == true,
        "expanded tree includes label text"
    )
}

func checkEditableSourceNodeIDMapsPresentationChildrenToInstance() throws {
    let instanceID = fixedUUID("00000000-0000-0000-0000-00000000c163")
    let instance = DesignNode(
        id: instanceID,
        type: .instance,
        name: "SharedButton",
        x: 12,
        y: 24,
        width: 120,
        height: 44,
        componentID: libraryComponentID
    )
    let document = DesignDocument(
        id: UUID(),
        pageID: libraryPageID,
        name: "Uses Library",
        root: DesignNode(
            id: UUID(),
            type: .frame,
            name: "Screen",
            x: 0,
            y: 0,
            width: 390,
            height: 844,
            children: [instance]
        )
    )
    let libraryComponent = DesignComponent(
        id: libraryComponentID,
        name: "SharedButton",
        root: DesignNode(
            id: UUID(),
            type: .frame,
            name: "Button",
            x: 0,
            y: 0,
            width: 120,
            height: 44,
            hoverFill: "#1D4ED8",
            pressFill: "#1E40AF",
            children: [
                DesignNode(
                    id: UUID(),
                    type: .text,
                    name: "Label",
                    x: 0,
                    y: 12,
                    width: 120,
                    height: 20,
                    text: "Shared",
                    fill: "#FFFFFF",
                    children: []
                )
            ]
        )
    )

    let presented = DesignComponentResolver.presentationDocument(
        document,
        library: [libraryComponent]
    )
    guard let labelID = presented.root.children.first?.children.first?.id else {
        throw CheckFailure(description: "presentation tree should include expanded label")
    }
    let resolved = DesignComponentResolver.editableSourceNodeID(
        forPresentationNodeID: labelID,
        in: document,
        library: [libraryComponent]
    )
    try check(resolved == instanceID, "presentation label click should map to source instance")
}

func checkComponentLibraryPackageRoundTrip() throws {
    let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        .appendingPathComponent("notion-diy-m2-16-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let packageURL = root.appendingPathComponent("Demo.notdiy", isDirectory: true)
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Component Library Demo",
        now: Date(timeIntervalSince1970: 1_700_000_000),
        id: fixedUUID("00000000-0000-0000-0000-00000000c162")
    )

    let componentRoot = DesignNode(
        id: UUID(),
        type: .frame,
        name: "Chip",
        x: 0,
        y: 0,
        width: 64,
        height: 24,
        fill: "#2563EB"
    )
    let libraryDoc = DesignComponentDocument(
        id: libraryComponentID,
        name: "Chip",
        root: componentRoot
    )
    state.componentLibraryDocuments[libraryDoc.id] = libraryDoc

    try ProjectPackageWriter.save(
        dirtyManifest: false,
        dirtyPageIDs: [],
        dirtyComponentLibraryIDs: [libraryDoc.id],
        from: state,
        packageURL: packageURL
    )

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(
        loaded.componentLibraryDocuments[libraryComponentID]?.name == "Chip",
        "component library reloads from components/"
    )

    let fileURL = ProjectPackagePaths.componentURL(componentID: libraryComponentID, in: packageURL)
    try check(
        FileManager.default.fileExists(atPath: fileURL.path),
        "components/<id>.json should exist"
    )

    state.componentLibraryDocuments.removeValue(forKey: libraryComponentID)
    try ProjectPackageWriter.save(
        dirtyManifest: false,
        dirtyPageIDs: [],
        dirtyComponentLibraryIDs: [libraryComponentID],
        from: state,
        packageURL: packageURL
    )
    try check(
        !FileManager.default.fileExists(atPath: fileURL.path),
        "deleting library component should remove file"
    )
}
