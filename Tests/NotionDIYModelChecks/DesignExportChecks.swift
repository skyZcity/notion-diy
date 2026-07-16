import CoreGraphics
import Foundation
import NotionDIYCore

private let exportPageID = fixedUUID("00000000-0000-0000-0000-00000000e101")

func runDesignExportChecks() throws {
    try checkDesignHTMLExportWritesFiles()
    try checkDesignHTMLExportRejectsExistingOutput()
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

    let html = try String(contentsOf: indexURL, encoding: .utf8)
    try check(html.contains(document.id.uuidString), "HTML should contain design id")
    try check(html.contains(document.name), "HTML should contain design name")
    try check(html.contains("setViewport({ width: 768, height: 1024 })"), "HTML should contain tablet viewport")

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
