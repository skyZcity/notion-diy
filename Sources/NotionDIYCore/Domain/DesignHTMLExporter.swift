import Foundation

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
        rendererJavaScript: String
    ) throws {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDir),
              isDir.boolValue
        else {
            throw DesignHTMLExportError.directoryMissing
        }

        let indexURL = directory.appendingPathComponent("index.html")
        let jsURL = directory.appendingPathComponent("renderer.js")
        if FileManager.default.fileExists(atPath: indexURL.path)
            || FileManager.default.fileExists(atPath: jsURL.path)
        {
            throw DesignHTMLExportError.outputExists
        }

        guard case .success = document.validate() else {
            throw DesignHTMLExportError.encodingFailed
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(document),
              let json = String(data: data, encoding: .utf8)
        else {
            throw DesignHTMLExportError.encodingFailed
        }

        let safeJSON = json.replacingOccurrences(of: "<", with: "\\u003c")
        let w = Int(device.size.width)
        let h = Int(device.size.height)
        let html = """
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>\(escapeHTML(document.name))</title>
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
            window.__notiondiy.setDesign(\(safeJSON));
            window.__notiondiy.setViewport({ width: \(w), height: \(h) });
          </script>
        </body>
        </html>
        """

        do {
            try rendererJavaScript.write(to: jsURL, atomically: true, encoding: .utf8)
            try html.write(to: indexURL, atomically: true, encoding: .utf8)
        } catch {
            throw DesignHTMLExportError.writeFailed
        }
    }

    private static func escapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
