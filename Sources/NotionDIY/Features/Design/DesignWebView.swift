import AppKit
import NotionDIYCore
import SwiftUI
import WebKit

struct DesignWebView: NSViewRepresentable {
    let design: DesignDocument
    var device: DesignPreviewDevice = .phone
    var onRendererError: ((String) -> Void)?
    var onOpenPage: ((UUID) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(onRendererError: onRendererError, onOpenPage: onOpenPage)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator, name: "designBridge")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.webView = webView
        context.coordinator.design = design
        context.coordinator.device = device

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
        context.coordinator.design = design
        context.coordinator.device = device
        context.coordinator.pushDesignIfReady()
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
        var device: DesignPreviewDevice = .phone
        var onRendererError: ((String) -> Void)?
        var onOpenPage: ((UUID) -> Void)?
        private var isReady = false

        init(onRendererError: ((String) -> Void)?, onOpenPage: ((UUID) -> Void)?) {
            self.onRendererError = onRendererError
            self.onOpenPage = onOpenPage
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
            default:
                break
            }
        }

        func pushDesignIfReady() {
            guard isReady, let webView, let design else { return }

            do {
                let resolved = DesignComponentResolver.presentationDocument(design, device: device)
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
                    }
                }
            } catch {
                onRendererError?(error.localizedDescription)
            }
        }
    }
}
