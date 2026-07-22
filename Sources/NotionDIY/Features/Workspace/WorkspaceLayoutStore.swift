import Combine
import Foundation

enum WorkspacePaneID: String, CaseIterable, Identifiable {
    case pageTree, editor, preview, ai
    var id: String { rawValue }
}

@MainActor
final class WorkspaceLayoutStore: ObservableObject {
    static let keyPrefix = "notiondiy.workspaceLayout."
    static let defaultPageTreeWidth: Double = 220
    static let defaultPreviewWidth: Double = 360
    static let defaultAIWidth: Double = 300

    @Published var pageTreeVisible: Bool
    @Published var editorVisible: Bool
    @Published var previewVisible: Bool
    @Published var aiVisible: Bool
    @Published var pageTreeWidth: Double
    @Published var previewWidth: Double
    @Published var aiWidth: Double
    @Published var exclusivePane: WorkspacePaneID?

    var isExclusive: Bool { exclusivePane != nil }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let p = Self.keyPrefix
        func boolKey(_ name: String, default def: Bool) -> Bool {
            defaults.object(forKey: p + name) == nil ? def : defaults.bool(forKey: p + name)
        }
        func doubleKey(_ name: String, default def: Double) -> Double {
            let value = defaults.double(forKey: p + name)
            return value == 0 && defaults.object(forKey: p + name) == nil ? def : value
        }
        pageTreeVisible = boolKey("pageTreeVisible", default: true)
        editorVisible = boolKey("editorVisible", default: true)
        previewVisible = boolKey("previewVisible", default: true)
        aiVisible = boolKey("aiVisible", default: true)
        pageTreeWidth = doubleKey("pageTreeWidth", default: Self.defaultPageTreeWidth)
        previewWidth = doubleKey("previewWidth", default: Self.defaultPreviewWidth)
        aiWidth = doubleKey("aiWidth", default: Self.defaultAIWidth)
        let exclusiveRaw = defaults.string(forKey: p + "exclusivePane") ?? ""
        exclusivePane = WorkspacePaneID(rawValue: exclusiveRaw)
        let needsPersist = visibleCount() == 0
            || pageTreeWidth < 180
            || previewWidth < 240
            || aiWidth < 180
        sanitize()
        if needsPersist {
            persist()
        }
    }

    func setVisible(_ pane: WorkspacePaneID, _ visible: Bool) {
        switch pane {
        case .pageTree: pageTreeVisible = visible
        case .editor: editorVisible = visible
        case .preview: previewVisible = visible
        case .ai: aiVisible = visible
        }
        if visibleCount() == 0 {
            editorVisible = true
        }
        persist()
    }

    func toggleExclusive(_ pane: WorkspacePaneID) {
        exclusivePane = (exclusivePane == pane) ? nil : pane
        persist()
    }

    func clearExclusive() {
        exclusivePane = nil
        persist()
    }

    func persistWidths() {
        sanitize()
        persist()
    }

    private func visibleCount() -> Int {
        [pageTreeVisible, editorVisible, previewVisible, aiVisible].filter { $0 }.count
    }

    private func sanitize() {
        if visibleCount() == 0 { editorVisible = true }
        pageTreeWidth = max(180, pageTreeWidth)
        previewWidth = max(240, previewWidth)
        aiWidth = max(180, aiWidth)
    }

    private func persist() {
        sanitize()
        let p = Self.keyPrefix
        defaults.set(pageTreeVisible, forKey: p + "pageTreeVisible")
        defaults.set(editorVisible, forKey: p + "editorVisible")
        defaults.set(previewVisible, forKey: p + "previewVisible")
        defaults.set(aiVisible, forKey: p + "aiVisible")
        defaults.set(pageTreeWidth, forKey: p + "pageTreeWidth")
        defaults.set(previewWidth, forKey: p + "previewWidth")
        defaults.set(aiWidth, forKey: p + "aiWidth")
        defaults.set(exclusivePane?.rawValue ?? "", forKey: p + "exclusivePane")
    }
}
