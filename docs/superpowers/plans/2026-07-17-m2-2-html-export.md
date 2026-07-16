# M2-2 HTML Export Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将当前页 Design JSON 导出为离线 `index.html` + `renderer.js`，与预览同源渲染。

**Architecture:** Core `DesignHTMLExporter` 生成 HTML 并写盘；App 选目录 + 从 Bundle 读 `renderer.js`；Design 工具栏/菜单触发。

**Tech Stack:** Swift 6、现有 DesignRenderer、`NotionDIYModelChecks`

**Spec:** `docs/superpowers/specs/2026-07-17-m2-2-html-export-design.md`

## Global Constraints

- 输出仅 `index.html` + `renderer.js`；视口用当前 `DesignPreviewDevice`
- 目标目录已有 `index.html` → `.outputExists`，不静默覆盖
- 无 schema 变更
- 验证：`swift build`、`swift run NotionDIYModelChecks`

---

### Task 1: DesignHTMLExporter + ModelChecks

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignHTMLExporter.swift`
- Create: `Tests/NotionDIYModelChecks/DesignExportChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

**Interfaces:**
- Produces: `DesignHTMLExporter.export(document:device:toDirectory:rendererJavaScript:)` throws `DesignHTMLExportError`

- [ ] **Step 1: Checks** — temp dir export sample; files exist; HTML contains uuid and setViewport numbers; second export to same dir fails `outputExists`

- [ ] **Step 2:** implement exporter

```swift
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
        else { throw DesignHTMLExportError.directoryMissing }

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
        else { throw DesignHTMLExportError.encodingFailed }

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
            window.__notiondiy.setDesign(\(json));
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
```

Note: embedding JSON via `setDesign(\(json))` — JSON from JSONEncoder is safe as JS object literal when UTF-8 encoded without `</script>` breaks; escape `</` in json string as `<\/` if needed:

```swift
let safeJSON = json.replacingOccurrences(of: "<", with: "\\u003c")
```

- [ ] **Step 3:** build + checks pass

- [ ] **Step 4: Commit** `feat(core): export DesignDocument to static HTML`

---

### Task 2: Panels + Store/UI + L10n

**Files:**
- Modify: `Sources/NotionDIY/App/ProjectFilePanels.swift` — `pickExportDirectory()`
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift` — export button using `previewDevice`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift` — optional thin helper or export from pane
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift` — menu item if easy; else pane-only OK for M2-2
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

**Interfaces:**
- Read renderer from `Bundle.module` `DesignRenderer/renderer.js`
- Call `DesignHTMLExporter.export(...)`

- [ ] Export button in toolbar when design present
- [ ] On success: reveal in Finder
- [ ] L10n en/zh

- [ ] Commit `feat(app): export design HTML from preview pane`

---

### Task 3: README + verify

- README M2-2 notes + links
- `swift build && swift run NotionDIYModelChecks`
- Commit `docs: note M2-2 HTML export in README`

---

## Spec Coverage

| Spec | Task |
|------|------|
| Exporter + errors | 1 |
| UI + panel + L10n | 2 |
| README | 3 |
