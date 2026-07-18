import CoreGraphics
import Foundation
import NotionDIYCore

private let exportPageID = fixedUUID("00000000-0000-0000-0000-00000000e101")
private let exportLinkedPageID = fixedUUID("00000000-0000-0000-0000-00000000e102")

func runDesignExportChecks() throws {
    try checkDesignHTMLExportWritesFiles()
    try checkDesignHTMLExportRejectsExistingOutput()
    try checkDesignHTMLExportMultipageSite()
    try checkDesignReviewPackExport()
}

private func sampleExportDocument() -> DesignDocument {
    DesignDocument.sample(pageID: exportPageID, name: "Export Sample")
}

private let stubRendererJS = "// notiondiy renderer stub\n"

func checkDesignHTMLExportWritesFiles() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-export-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    defer {
        try? FileManager.default.removeItem(at: tempDir)
    }

    let document = sampleExportDocument()
    let device = DesignPreviewDevice.tablet

    try DesignHTMLExporter.export(
        document: document,
        device: device,
        toDirectory: tempDir,
        rendererJavaScript: stubRendererJS
    )

    let indexURL = tempDir.appendingPathComponent("index.html")
    let jsURL = tempDir.appendingPathComponent("renderer.js")

    try check(FileManager.default.fileExists(atPath: indexURL.path), "index.html should exist")
    try check(FileManager.default.fileExists(atPath: jsURL.path), "renderer.js should exist")
    try check(
        !FileManager.default.fileExists(atPath: tempDir.appendingPathComponent("page-\(exportPageID.uuidString).html").path),
        "Single-page export should not create page-*.html"
    )

    let html = try String(contentsOf: indexURL, encoding: .utf8)
    try check(html.contains(document.id.uuidString), "HTML should contain design id")
    try check(html.contains(document.name), "HTML should contain design name")
    try check(html.contains("setViewport({ width: 768, height: 1024 })"), "HTML should contain tablet viewport")
    try check(html.contains("window.__notiondiyPageFiles"), "HTML should contain pageFiles map")

    let js = try String(contentsOf: jsURL, encoding: .utf8)
    try check(js == stubRendererJS, "renderer.js should match bundled source")
}

func checkDesignHTMLExportRejectsExistingOutput() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-export-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    defer {
        try? FileManager.default.removeItem(at: tempDir)
    }

    let document = sampleExportDocument()

    try DesignHTMLExporter.export(
        document: document,
        device: .phone,
        toDirectory: tempDir,
        rendererJavaScript: stubRendererJS
    )

    do {
        try DesignHTMLExporter.export(
            document: document,
            device: .phone,
            toDirectory: tempDir,
            rendererJavaScript: stubRendererJS
        )
        try check(false, "Second export should fail when output already exists")
    } catch let error as DesignHTMLExportError {
        try check(error == .outputExists, "Expected outputExists, got \(error)")
    }
}

func checkDesignHTMLExportMultipageSite() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-export-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    defer {
        try? FileManager.default.removeItem(at: tempDir)
    }

    var startDocument = DesignDocument.sample(pageID: exportPageID, name: "Start Page")
    var linkedDocument = DesignDocument.sample(pageID: exportLinkedPageID, name: "Linked Page")

    startDocument.root.children[1].linkPageID = exportLinkedPageID
    linkedDocument.root.children[1].linkPageID = exportPageID

    let pages = [
        DesignHTMLExportPage(pageID: exportPageID, document: startDocument),
        DesignHTMLExportPage(pageID: exportLinkedPageID, document: linkedDocument),
    ]

    try DesignHTMLExporter.exportSite(
        startPageID: exportPageID,
        pages: pages,
        device: .phone,
        toDirectory: tempDir,
        rendererJavaScript: stubRendererJS
    )

    let indexURL = tempDir.appendingPathComponent("index.html")
    let linkedURL = tempDir.appendingPathComponent("page-\(exportLinkedPageID.uuidString).html")
    let jsURL = tempDir.appendingPathComponent("renderer.js")

    try check(FileManager.default.fileExists(atPath: indexURL.path), "index.html should exist")
    try check(FileManager.default.fileExists(atPath: linkedURL.path), "linked page HTML should exist")
    try check(FileManager.default.fileExists(atPath: jsURL.path), "renderer.js should exist")

    let files = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
    let htmlFiles = files.filter { $0.hasSuffix(".html") }
    try check(files.count == 3, "Multipage export should write three files total")
    try check(htmlFiles.count == 2, "Multipage export should write exactly two HTML files")

    let indexHTML = try String(contentsOf: indexURL, encoding: .utf8)
    try check(indexHTML.contains("window.__notiondiyPageFiles"), "index.html should contain pageFiles")
    try check(
        indexHTML.contains("\"\(exportPageID.uuidString)\":\"index.html\""),
        "pageFiles should map start page to index.html"
    )
    try check(
        indexHTML.contains("\"\(exportLinkedPageID.uuidString)\":\"page-\(exportLinkedPageID.uuidString).html\""),
        "pageFiles should map linked page to page-*.html"
    )

    let linkedHTML = try String(contentsOf: linkedURL, encoding: .utf8)
    try check(linkedHTML.contains("window.__notiondiyPageFiles"), "linked HTML should contain pageFiles")
    try check(linkedHTML.contains(linkedDocument.name), "linked HTML should contain linked design name")
}

func checkDesignReviewPackExport() throws {
    let parentDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-review-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)

    defer {
        try? FileManager.default.removeItem(at: parentDir)
    }

    let packageURL = parentDir.appendingPathComponent("Sample.notdiyreview", isDirectory: true)
    let exportedAt = Date(timeIntervalSince1970: 1_700_000_000)

    var startDocument = DesignDocument.sample(pageID: exportPageID, name: "Start Page")
    let linkedDocument = DesignDocument.sample(pageID: exportLinkedPageID, name: "Linked Page")
    startDocument.root.children[1].linkPageID = exportLinkedPageID

    let pages = [
        DesignHTMLExportPage(pageID: exportPageID, document: startDocument),
        DesignHTMLExportPage(pageID: exportLinkedPageID, document: linkedDocument),
    ]

    try DesignReviewExporter.export(
        title: "Demo Review",
        startPageID: exportPageID,
        pages: pages,
        device: .tablet,
        toPackageDirectory: packageURL,
        rendererJavaScript: stubRendererJS,
        exportedAt: exportedAt
    )

    var isDir: ObjCBool = false
    try check(
        FileManager.default.fileExists(atPath: packageURL.path, isDirectory: &isDir) && isDir.boolValue,
        "Review pack should be a directory"
    )

    let indexURL = packageURL.appendingPathComponent("index.html")
    let linkedURL = packageURL.appendingPathComponent("page-\(exportLinkedPageID.uuidString).html")
    let jsURL = packageURL.appendingPathComponent("renderer.js")
    let metadataURL = packageURL.appendingPathComponent(DesignReviewPackDocument.metadataFileName)

    try check(FileManager.default.fileExists(atPath: indexURL.path), "review pack should contain index.html")
    try check(FileManager.default.fileExists(atPath: linkedURL.path), "review pack should contain linked page HTML")
    try check(FileManager.default.fileExists(atPath: jsURL.path), "review pack should contain renderer.js")
    try check(FileManager.default.fileExists(atPath: metadataURL.path), "review pack should contain review.json")

    let metadata = try DesignReviewExporter.readMetadata(from: packageURL)
    try check(metadata.title == "Demo Review", "review.json title should match export")
    try check(metadata.device == .tablet, "review.json device should match export")
    try check(metadata.startPageID == exportPageID, "review.json startPageID should match")
    try check(metadata.pages.count == 2, "review.json should list two pages")
    try check(
        metadata.pages.first?.fileName == "index.html",
        "start page should map to index.html in review.json"
    )
    try check(
        metadata.pages.contains(where: { $0.pageID == exportLinkedPageID && $0.fileName == "page-\(exportLinkedPageID.uuidString).html" }),
        "linked page should map to page-*.html in review.json"
    )
}
