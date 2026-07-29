import Combine
import Foundation
import NotionDIYCore

@MainActor
final class WorkspaceLayoutStore: ObservableObject {
    static let keyPrefix = "notiondiy.workspaceLayout."

    @Published private(set) var preferences: WorkspaceLayoutPreferences

    var mode: WorkspaceMode { preferences.mode }
    var compactPane: CompactPrototypePane { preferences.compactPane }
    var isFileTreeVisible: Bool { preferences.isFileTreeVisible }
    var isContentAIVisible: Bool { preferences.isContentAIVisible }
    var isPreviewUtilityVisible: Bool { preferences.isPreviewUtilityVisible }
    var previewUtilitySection: PreviewUtilitySection { preferences.previewUtilitySection }
    var pageTreeWidth: Double { preferences.pageTreeWidth }
    var aiWidth: Double { preferences.aiWidth }
    var focusTarget: WorkspaceFocusTarget? { preferences.focusTarget }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedVersion = Self.storedVersion(in: defaults)
        let current = storedVersion == WorkspaceLayoutPreferences.currentVersion
            ? Self.readV2Preferences(from: defaults)
            : nil
        let legacy = storedVersion == WorkspaceLayoutPreferences.currentVersion
            ? LegacyWorkspaceLayoutPreferences(
                pageTreeWidth: nil,
                aiWidth: nil,
                exclusivePaneRawValue: nil
            )
            : Self.readLegacyPreferences(from: defaults)

        preferences = WorkspaceLayoutPreferences.resolve(
            storedVersion: storedVersion,
            current: current,
            legacy: legacy
        )
        persist()
    }

    func setMode(_ mode: WorkspaceMode) {
        update {
            $0.mode = mode
            $0.focusTarget = nil
        }
    }

    func setCompactPane(_ pane: CompactPrototypePane) {
        update { $0.compactPane = pane }
    }

    func setFileTreeVisible(_ visible: Bool) {
        update { $0.isFileTreeVisible = visible }
    }

    func setContentAIVisible(_ visible: Bool) {
        update { $0.isContentAIVisible = visible }
    }

    func showPreviewUtility(_ section: PreviewUtilitySection) {
        update {
            $0.previewUtilitySection = section
            $0.isPreviewUtilityVisible = true
        }
    }

    func closePreviewUtility() {
        update { $0.isPreviewUtilityVisible = false }
    }

    @discardableResult
    func dismissTopmostVisibleDrawer(
        isCompact: Bool
    ) -> WorkspaceOverlayDismissalPolicy.Drawer? {
        var next = preferences
        guard let dismissedDrawer = WorkspaceOverlayDismissalPolicy.dismissTopmostVisibleDrawer(
            preferences: &next,
            isCompact: isCompact
        ) else {
            return nil
        }
        preferences = next.sanitized()
        persist()
        return dismissedDrawer
    }

    func toggleFocus(_ target: WorkspaceFocusTarget) {
        update {
            $0.focusTarget = $0.focusTarget == target ? nil : target
        }
    }

    func clearFocus() {
        update { $0.focusTarget = nil }
    }

    func updatePageTreeWidth(_ width: Double) {
        update { $0.pageTreeWidth = width }
    }

    func updateAIWidth(_ width: Double) {
        update { $0.aiWidth = width }
    }

    private func update(_ change: (inout WorkspaceLayoutPreferences) -> Void) {
        var next = preferences
        change(&next)
        preferences = next.sanitized()
        persist()
    }

    private func persist() {
        let p = Self.keyPrefix
        defaults.set(WorkspaceLayoutPreferences.currentVersion, forKey: p + "layoutVersion")
        defaults.set(preferences.mode.rawValue, forKey: p + "mode")
        defaults.set(preferences.compactPane.rawValue, forKey: p + "compactPane")
        defaults.set(preferences.isFileTreeVisible, forKey: p + "isFileTreeVisible")
        defaults.set(preferences.isContentAIVisible, forKey: p + "isContentAIVisible")
        defaults.set(preferences.isPreviewUtilityVisible, forKey: p + "isPreviewUtilityVisible")
        defaults.set(preferences.previewUtilitySection.rawValue, forKey: p + "previewUtilitySection")
        defaults.set(preferences.pageTreeWidth, forKey: p + "pageTreeWidth")
        defaults.set(preferences.aiWidth, forKey: p + "aiWidth")
        defaults.set(preferences.focusTarget?.rawValue ?? "", forKey: p + "focusTarget")
    }

    private static func storedVersion(in defaults: UserDefaults) -> Int? {
        guard let value = defaults.object(forKey: keyPrefix + "layoutVersion") as? NSNumber else {
            return nil
        }
        return value.doubleValue == Double(WorkspaceLayoutPreferences.currentVersion)
            ? WorkspaceLayoutPreferences.currentVersion
            : nil
    }

    private static func readV2Preferences(from defaults: UserDefaults) -> WorkspaceLayoutPreferences {
        let p = keyPrefix
        return WorkspaceLayoutPreferences(
            mode: defaults.string(forKey: p + "mode").flatMap(WorkspaceMode.init(rawValue:)) ?? .prototype,
            compactPane: defaults.string(forKey: p + "compactPane").flatMap(CompactPrototypePane.init(rawValue:)) ?? .preview,
            isFileTreeVisible: boolValue("isFileTreeVisible", default: true, from: defaults),
            isContentAIVisible: boolValue("isContentAIVisible", default: false, from: defaults),
            isPreviewUtilityVisible: boolValue("isPreviewUtilityVisible", default: false, from: defaults),
            previewUtilitySection: defaults.string(forKey: p + "previewUtilitySection").flatMap(PreviewUtilitySection.init(rawValue:)) ?? .inspector,
            pageTreeWidth: doubleValue("pageTreeWidth", default: WorkspaceLayoutPreferences.defaultPageTreeWidth, from: defaults),
            aiWidth: doubleValue("aiWidth", default: WorkspaceLayoutPreferences.defaultAIWidth, from: defaults),
            focusTarget: defaults.string(forKey: p + "focusTarget").flatMap(WorkspaceFocusTarget.init(rawValue:))
        )
    }

    private static func readLegacyPreferences(from defaults: UserDefaults) -> LegacyWorkspaceLayoutPreferences {
        LegacyWorkspaceLayoutPreferences(
            pageTreeWidth: optionalDoubleValue("pageTreeWidth", from: defaults),
            aiWidth: optionalDoubleValue("aiWidth", from: defaults),
            exclusivePaneRawValue: defaults.string(forKey: keyPrefix + "exclusivePane")
        )
    }

    private static func boolValue(_ name: String, default defaultValue: Bool, from defaults: UserDefaults) -> Bool {
        let key = keyPrefix + name
        return defaults.object(forKey: key) == nil ? defaultValue : defaults.bool(forKey: key)
    }

    private static func doubleValue(_ name: String, default defaultValue: Double, from defaults: UserDefaults) -> Double {
        optionalDoubleValue(name, from: defaults) ?? defaultValue
    }

    private static func optionalDoubleValue(_ name: String, from defaults: UserDefaults) -> Double? {
        let key = keyPrefix + name
        guard defaults.object(forKey: key) != nil else { return nil }
        return defaults.double(forKey: key)
    }
}
