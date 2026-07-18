import Foundation

public struct DesignHTMLExportPage: Equatable, Sendable {
    public var pageID: UUID
    public var document: DesignDocument

    public init(pageID: UUID, document: DesignDocument) {
        self.pageID = pageID
        self.document = document
    }
}

public enum DesignHTMLExportError: Error, Equatable, Sendable {
    case directoryMissing
    case outputExists
    case encodingFailed
    case writeFailed
}

public enum DesignHTMLExporter {
    public static func export(
        document: DesignDocument,
        device: DesignPreviewDevice,
        toDirectory directory: URL,
        rendererJavaScript: String,
        library: [DesignComponent] = []
    ) throws {
        try exportSite(
            startPageID: document.pageID,
            pages: [DesignHTMLExportPage(pageID: document.pageID, document: document)],
            device: device,
            toDirectory: directory,
            rendererJavaScript: rendererJavaScript,
            library: library
        )
    }

    public static func exportSite(
        startPageID: UUID,
        pages: [DesignHTMLExportPage],
        device: DesignPreviewDevice,
        toDirectory directory: URL,
        rendererJavaScript: String,
        library: [DesignComponent] = []
    ) throws {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDir),
              isDir.boolValue
        else {
            throw DesignHTMLExportError.directoryMissing
        }

        let pageFiles = pageFileMap(startPageID: startPageID, pages: pages)
        let targetURLs = outputURLs(in: directory, pageFiles: pageFiles)

        if targetURLs.contains(where: { FileManager.default.fileExists(atPath: $0.path) }) {
            throw DesignHTMLExportError.outputExists
        }

        guard let pageFilesJSON = encodePageFilesJSON(pageFiles) else {
            throw DesignHTMLExportError.encodingFailed
        }

        let w = Int(device.size.width)
        let h = Int(device.size.height)

        var htmlByFile: [String: String] = [:]
        for page in pages {
            guard case .success = page.document.validate(library: library) else {
                throw DesignHTMLExportError.encodingFailed
            }

            guard let json = encodeDesignJSON(page.document, device: device, library: library) else {
                throw DesignHTMLExportError.encodingFailed
            }

            let fileName = pageFiles[page.pageID.uuidString] ?? "page-\(page.pageID.uuidString).html"
            htmlByFile[fileName] = makeHTML(
                title: page.document.name,
                designJSON: json,
                pageFilesJSON: pageFilesJSON,
                viewportWidth: w,
                viewportHeight: h
            )
        }

        let jsURL = directory.appendingPathComponent("renderer.js")

        do {
            try rendererJavaScript.write(to: jsURL, atomically: true, encoding: .utf8)
            for (fileName, html) in htmlByFile {
                let url = directory.appendingPathComponent(fileName)
                try html.write(to: url, atomically: true, encoding: .utf8)
            }
        } catch {
            throw DesignHTMLExportError.writeFailed
        }
    }

    private static func pageFileMap(
        startPageID: UUID,
        pages: [DesignHTMLExportPage]
    ) -> [String: String] {
        var map: [String: String] = [:]
        for page in pages {
            let fileName = page.pageID == startPageID
                ? "index.html"
                : "page-\(page.pageID.uuidString).html"
            map[page.pageID.uuidString] = fileName
        }
        return map
    }

    private static func outputURLs(in directory: URL, pageFiles: [String: String]) -> [URL] {
        var urls = [directory.appendingPathComponent("renderer.js")]
        for fileName in Set(pageFiles.values) {
            urls.append(directory.appendingPathComponent(fileName))
        }
        return urls
    }

    private static func encodePageFilesJSON(_ pageFiles: [String: String]) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(pageFiles),
              let json = String(data: data, encoding: .utf8)
        else {
            return nil
        }
        return json
    }

    private static func encodeDesignJSON(
        _ document: DesignDocument,
        device: DesignPreviewDevice,
        library: [DesignComponent]
    ) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let resolved = DesignComponentResolver.presentationDocument(
            document,
            device: device,
            library: library
        )
        guard let data = try? encoder.encode(resolved),
              let json = String(data: data, encoding: .utf8)
        else {
            return nil
        }
        return json.replacingOccurrences(of: "<", with: "\\u003c")
    }

    private static func makeHTML(
        title: String,
        designJSON: String,
        pageFilesJSON: String,
        viewportWidth: Int,
        viewportHeight: Int
    ) -> String {
        """
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>\(escapeHTML(title))</title>
          <style>
            * { box-sizing: border-box; margin: 0; padding: 0; }
            html, body { width: 100%; height: 100%; background: #e5e7eb;
              font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
              display: flex; align-items: center; justify-content: center; }
            #stage { position: relative; overflow: hidden;
              box-shadow: 0 8px 24px rgba(15, 23, 42, 0.12); background: #fff; }
            #viewport { transform-origin: center center; }
          </style>
        </head>
        <body>
          <div id="stage"><div id="viewport"></div></div>
          <script src="renderer.js"></script>
          <script>
            window.__notiondiyPageFiles = \(pageFilesJSON);
            window.__notiondiy.setDesign(\(designJSON));
            window.__notiondiy.setViewport({ width: \(viewportWidth), height: \(viewportHeight) });
          </script>
        </body>
        </html>
        """
    }

    private static func escapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
