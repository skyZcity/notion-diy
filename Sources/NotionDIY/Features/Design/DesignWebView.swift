import AppKit
import NotionDIYCore
import SwiftUI
import WebKit

/// Canvas preview should receive pointer events but not steal keyboard/IME focus from inspectors.
private final class CanvasWKWebView: WKWebView {
    override var acceptsFirstResponder: Bool { false }

    override func becomeFirstResponder() -> Bool { false }
}

struct DesignWebView: NSViewRepresentable {
    let design: DesignDocument
    var library: [DesignComponent] = []
    var device: DesignPreviewDevice = .phone
    var selectedNodeIDs: [UUID] = []
    var annotationHighlights: [(nodeID: UUID, label: String)] = []
    var interactionMode: DesignPreviewInteractionMode = .edit
    var onRendererError: ((String) -> Void)?
    var onOpenPage: ((UUID) -> Void)? = nil
    var onSelectNodes: (([UUID]) -> Void)? = nil
    var onMoveNode: ((UUID, Double, Double) -> Void)? = nil
    var onGroupNodes: ((Set<UUID>) -> Void)? = nil
    var onUngroupNode: ((UUID) -> Void)? = nil
    var onDeleteNodes: ((Set<UUID>) -> Void)? = nil
    var onCopyNodesJSON: ((Set<UUID>) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onRendererError: onRendererError,
            onOpenPage: onOpenPage,
            onSelectNodes: onSelectNodes,
            onMoveNode: onMoveNode,
            onGroupNodes: onGroupNodes,
            onUngroupNode: onUngroupNode,
            onDeleteNodes: onDeleteNodes,
            onCopyNodesJSON: onCopyNodesJSON,
            interactionMode: interactionMode
        )
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator, name: "designBridge")

        let webView = CanvasWKWebView(frame: .zero, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.webView = webView
        context.coordinator.design = design
        context.coordinator.library = library
        context.coordinator.device = device
        context.coordinator.interactionMode = interactionMode
        context.coordinator.annotationHighlights = annotationHighlights

        if let htmlURL = Self.rendererHTMLURL() {
            webView.loadFileURL(htmlURL, allowingReadAccessTo: htmlURL.deletingLastPathComponent())
        } else {
            onRendererError?(L10n.tr("design.error.rendererMissing"))
        }

        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.onRendererError = onRendererError
        context.coordinator.onOpenPage = onOpenPage
        context.coordinator.onSelectNodes = onSelectNodes
        context.coordinator.onMoveNode = onMoveNode
        context.coordinator.onGroupNodes = onGroupNodes
        context.coordinator.onUngroupNode = onUngroupNode
        context.coordinator.onDeleteNodes = onDeleteNodes
        context.coordinator.onCopyNodesJSON = onCopyNodesJSON
        context.coordinator.design = design
        context.coordinator.library = library
        context.coordinator.device = device
        context.coordinator.selectedNodeIDs = selectedNodeIDs
        context.coordinator.annotationHighlights = annotationHighlights
        context.coordinator.interactionMode = interactionMode
        context.coordinator.pushDesignIfReady()
        context.coordinator.pushSelectedNodesIfReady()
        context.coordinator.pushAnnotationsIfReady()
        context.coordinator.pushInteractionModeIfReady()
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "designBridge")
        coordinator.webView = nil
    }

    private static func rendererHTMLURL() -> URL? {
        rendererResourceURL(name: "index", extension: "html")
    }

    static func loadRendererJavaScript() -> String? {
        guard let url = rendererResourceURL(name: "renderer", extension: "js") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private static func rendererResourceURL(name: String, extension ext: String) -> URL? {
        if let url = Bundle.module.url(
            forResource: name,
            withExtension: ext,
            subdirectory: "DesignRenderer"
        ) {
            return url
        }
        if let url = Bundle.main.url(
            forResource: name,
            withExtension: ext,
            subdirectory: "DesignRenderer"
        ) {
            return url
        }
        return Bundle.main.url(forResource: name, withExtension: ext)
    }
}

extension DesignWebView {
    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler {
        weak var webView: WKWebView?
        var design: DesignDocument?
        var library: [DesignComponent] = []
        var device: DesignPreviewDevice = .phone
        var selectedNodeIDs: [UUID] = []
        var annotationHighlights: [(nodeID: UUID, label: String)] = []
        var interactionMode: DesignPreviewInteractionMode = .edit
        var onRendererError: ((String) -> Void)?
        var onOpenPage: ((UUID) -> Void)?
        var onSelectNodes: (([UUID]) -> Void)?
        var onMoveNode: ((UUID, Double, Double) -> Void)?
        var onGroupNodes: ((Set<UUID>) -> Void)?
        var onUngroupNode: ((UUID) -> Void)?
        var onDeleteNodes: ((Set<UUID>) -> Void)?
        var onCopyNodesJSON: ((Set<UUID>) -> Void)?
        private var isReady = false

        init(
            onRendererError: ((String) -> Void)?,
            onOpenPage: ((UUID) -> Void)?,
            onSelectNodes: (([UUID]) -> Void)?,
            onMoveNode: ((UUID, Double, Double) -> Void)?,
            onGroupNodes: ((Set<UUID>) -> Void)?,
            onUngroupNode: ((UUID) -> Void)?,
            onDeleteNodes: ((Set<UUID>) -> Void)?,
            onCopyNodesJSON: ((Set<UUID>) -> Void)?,
            interactionMode: DesignPreviewInteractionMode
        ) {
            self.onRendererError = onRendererError
            self.onOpenPage = onOpenPage
            self.onSelectNodes = onSelectNodes
            self.onMoveNode = onMoveNode
            self.onGroupNodes = onGroupNodes
            self.onUngroupNode = onUngroupNode
            self.onDeleteNodes = onDeleteNodes
            self.onCopyNodesJSON = onCopyNodesJSON
            self.interactionMode = interactionMode
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "designBridge",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String
            else {
                return
            }

            switch type {
            case "ready":
                isReady = true
                pushDesignIfReady()
            case "error":
                let messageText = body["message"] as? String ?? L10n.tr("design.error.renderer")
                onRendererError?(messageText)
            case "openURL":
                if let urlString = body["url"] as? String,
                   let url = URL(string: urlString) {
                    NSWorkspace.shared.open(url)
                }
            case "openPage":
                if let pageIDString = body["pageID"] as? String,
                   let pageID = UUID(uuidString: pageIDString) {
                    onOpenPage?(pageID)
                }
            case "selectNode":
                if let nodeIDString = body["nodeID"] as? String,
                   let nodeID = UUID(uuidString: nodeIDString) {
                    onSelectNodes?([nodeID])
                }
            case "selectNodes":
                let ids = parseNodeIDs(from: body["nodeIDs"])
                onSelectNodes?(ids)
            case "contextMenu":
                let ids = parseNodeIDs(from: body["nodeIDs"])
                let x = (body["x"] as? NSNumber)?.doubleValue ?? (body["x"] as? Double) ?? 0
                let y = (body["y"] as? NSNumber)?.doubleValue ?? (body["y"] as? Double) ?? 0
                if !ids.isEmpty {
                    onSelectNodes?(ids)
                    showContextMenu(for: ids, at: CGPoint(x: x, y: y))
                }
            case "moveNode":
                if let nodeIDString = body["nodeID"] as? String,
                   let nodeID = UUID(uuidString: nodeIDString)
                {
                    let x = (body["x"] as? NSNumber)?.doubleValue
                        ?? (body["x"] as? Double)
                        ?? 0
                    let y = (body["y"] as? NSNumber)?.doubleValue
                        ?? (body["y"] as? Double)
                        ?? 0
                    onMoveNode?(nodeID, x, y)
                }
            default:
                break
            }
        }

        private func parseNodeIDs(from value: Any?) -> [UUID] {
            guard let strings = value as? [String] else { return [] }
            return strings.compactMap(UUID.init(uuidString:))
        }

        private func showContextMenu(for nodeIDs: [UUID], at point: CGPoint) {
            guard let webView, interactionMode == .edit else { return }
            let idSet = Set(nodeIDs)
            let menu = NSMenu()

            let groupItem = NSMenuItem(
                title: L10n.tr("design.menu.group"),
                action: #selector(contextGroup),
                keyEquivalent: ""
            )
            groupItem.target = self
            groupItem.representedObject = idSet
            groupItem.isEnabled = idSet.count >= 2
            menu.addItem(groupItem)

            let ungroupItem = NSMenuItem(
                title: L10n.tr("design.menu.ungroup"),
                action: #selector(contextUngroup),
                keyEquivalent: ""
            )
            ungroupItem.target = self
            ungroupItem.representedObject = idSet
            ungroupItem.isEnabled = idSet.count == 1
            menu.addItem(ungroupItem)

            menu.addItem(.separator())

            let deleteItem = NSMenuItem(
                title: L10n.tr("design.menu.delete"),
                action: #selector(contextDelete),
                keyEquivalent: ""
            )
            deleteItem.target = self
            deleteItem.representedObject = idSet
            menu.addItem(deleteItem)

            let copyItem = NSMenuItem(
                title: L10n.tr("design.menu.copyCode"),
                action: #selector(contextCopy),
                keyEquivalent: ""
            )
            copyItem.target = self
            copyItem.representedObject = idSet
            menu.addItem(copyItem)

            let location = NSPoint(x: point.x, y: webView.bounds.height - point.y)
            menu.popUp(positioning: nil, at: location, in: webView)
        }

        @objc private func contextGroup(_ sender: NSMenuItem) {
            guard let ids = sender.representedObject as? Set<UUID> else { return }
            onGroupNodes?(ids)
        }

        @objc private func contextUngroup(_ sender: NSMenuItem) {
            guard let ids = sender.representedObject as? Set<UUID>,
                  let id = ids.first
            else { return }
            onUngroupNode?(id)
        }

        @objc private func contextDelete(_ sender: NSMenuItem) {
            guard let ids = sender.representedObject as? Set<UUID> else { return }
            onDeleteNodes?(ids)
        }

        @objc private func contextCopy(_ sender: NSMenuItem) {
            guard let ids = sender.representedObject as? Set<UUID> else { return }
            onCopyNodesJSON?(ids)
        }

        func pushDesignIfReady() {
            guard isReady, let webView, let design else { return }

            do {
                let resolved = DesignComponentResolver.presentationDocument(
                    design,
                    device: device,
                    library: library
                )
                let data = try JSONEncoder.projectEncoder.encode(resolved)
                guard let jsonString = String(data: data, encoding: .utf8) else {
                    onRendererError?(L10n.tr("design.error.renderer"))
                    return
                }
                let w = device.size.width
                let h = device.size.height
                let script = """
                window.__notiondiy.setDesign(\(jsonString));
                window.__notiondiy.setViewport({ width: \(w), height: \(h) });
                """
                webView.evaluateJavaScript(script) { _, error in
                    if let error {
                        Task { @MainActor in
                            self.onRendererError?(error.localizedDescription)
                        }
                    } else {
                        Task { @MainActor in
                            self.pushSelectedNodesIfReady()
                            self.pushAnnotationsIfReady()
                            self.pushInteractionModeIfReady()
                        }
                    }
                }
            } catch {
                onRendererError?(error.localizedDescription)
            }
        }

        func pushSelectedNodesIfReady() {
            guard isReady, let webView else { return }
            let literals = selectedNodeIDs.map { "\"\($0.uuidString)\"" }.joined(separator: ",")
            let script = "window.__notiondiy.setSelectedNodes([\(literals)]);"
            webView.evaluateJavaScript(script) { _, error in
                if let error {
                    Task { @MainActor in
                        self.onRendererError?(error.localizedDescription)
                    }
                }
            }
        }

        func pushAnnotationsIfReady() {
            guard isReady, let webView else { return }
            let items = annotationHighlights.map { item -> String in
                let escaped = item.label
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                return "{\"nodeID\":\"\(item.nodeID.uuidString)\",\"label\":\"\(escaped)\"}"
            }.joined(separator: ",")
            let script = "window.__notiondiy.setAnnotations([\(items)]);"
            webView.evaluateJavaScript(script) { _, error in
                if let error {
                    Task { @MainActor in
                        self.onRendererError?(error.localizedDescription)
                    }
                }
            }
        }

        func pushInteractionModeIfReady() {
            guard isReady, let webView else { return }
            let mode = interactionMode.rawValue
            let script = "window.__notiondiy.setInteractionMode(\"\(mode)\");"
            webView.evaluateJavaScript(script) { _, error in
                if let error {
                    Task { @MainActor in
                        self.onRendererError?(error.localizedDescription)
                    }
                }
            }
        }
    }
}

/// Renders AI-authored HTML mockups in the preview pane (preview-only, not editable in the inspector).
struct DesignHTMLWebView: NSViewRepresentable {
    let html: String
    var device: DesignPreviewDevice = .phone

    func makeNSView(context: Context) -> WKWebView {
        let webView = CanvasWKWebView(frame: .zero)
        webView.setValue(false, forKey: "drawsBackground")
        loadHTML(into: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        loadHTML(into: webView)
    }

    private func loadHTML(into webView: WKWebView) {
        let wrapped = Self.wrappedHTML(html)
        webView.loadHTMLString(wrapped, baseURL: nil)
    }

    static func wrappedHTML(_ html: String) -> String {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "<!DOCTYPE html><html><body></body></html>" }
        let lower = trimmed.lowercased()
        if lower.contains("<html") || lower.contains("<!doctype") {
            return trimmed
        }
        return """
        <!DOCTYPE html>
        <html lang="zh-Hans">
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width, initial-scale=1" />
          <style>
            * { box-sizing: border-box; }
            body {
              margin: 0;
              font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
              background: #f5f5f7;
            }
          </style>
        </head>
        <body>\(trimmed)</body>
        </html>
        """
    }
}
