import Foundation

public struct WorkspacePaneResizeSession: Equatable, Sendable {
    private var pageTreeWidth: Double?
    private var aiWidth: Double?

    public init() {}

    public mutating func update(
        _ pane: WorkspaceDesktopLayoutPolicy.Pane,
        width: Double
    ) {
        switch pane {
        case .pageTree:
            pageTreeWidth = width
        case .ai:
            aiWidth = width
        }
    }

    public mutating func cancel(_ pane: WorkspaceDesktopLayoutPolicy.Pane) {
        setTransientWidth(nil, for: pane)
    }

    public mutating func commit(
        _ pane: WorkspaceDesktopLayoutPolicy.Pane
    ) -> Double? {
        let width = transientWidth(for: pane)
        setTransientWidth(nil, for: pane)
        return width
    }

    public func transientWidth(
        for pane: WorkspaceDesktopLayoutPolicy.Pane
    ) -> Double? {
        switch pane {
        case .pageTree:
            pageTreeWidth
        case .ai:
            aiWidth
        }
    }

    public func effectiveWidth(
        for pane: WorkspaceDesktopLayoutPolicy.Pane,
        savedWidth: Double
    ) -> Double {
        transientWidth(for: pane) ?? savedWidth
    }

    private mutating func setTransientWidth(
        _ width: Double?,
        for pane: WorkspaceDesktopLayoutPolicy.Pane
    ) {
        switch pane {
        case .pageTree:
            pageTreeWidth = width
        case .ai:
            aiWidth = width
        }
    }
}

public enum WorkspaceOverlayDismissalPolicy {
    public enum Drawer: Equatable, Sendable {
        case fileTree
        case contentAI
        case previewUtility
    }

    public static func topmostVisibleDrawer(
        preferences: WorkspaceLayoutPreferences,
        isCompact: Bool
    ) -> Drawer? {
        if let focusTarget = preferences.focusTarget {
            return focusTarget == .preview && preferences.isPreviewUtilityVisible
                ? .previewUtility
                : nil
        }

        switch preferences.mode {
        case .prototype:
            if isCompact, preferences.isFileTreeVisible {
                return .fileTree
            }
            let previewIsVisible = !isCompact || preferences.compactPane == .preview
            return previewIsVisible && preferences.isPreviewUtilityVisible
                ? .previewUtility
                : nil

        case .content:
            if preferences.isContentAIVisible {
                return .contentAI
            }
            return isCompact && preferences.isFileTreeVisible
                ? .fileTree
                : nil
        }
    }

    @discardableResult
    public static func dismiss(
        _ drawer: Drawer,
        preferences: inout WorkspaceLayoutPreferences,
        isCompact: Bool
    ) -> Bool {
        guard topmostVisibleDrawer(
            preferences: preferences,
            isCompact: isCompact
        ) == drawer else {
            return false
        }

        switch drawer {
        case .fileTree:
            preferences.isFileTreeVisible = false
        case .contentAI:
            preferences.isContentAIVisible = false
        case .previewUtility:
            preferences.isPreviewUtilityVisible = false
        }
        return true
    }

    @discardableResult
    public static func dismissTopmostVisibleDrawer(
        preferences: inout WorkspaceLayoutPreferences,
        isCompact: Bool
    ) -> Drawer? {
        guard let drawer = topmostVisibleDrawer(
            preferences: preferences,
            isCompact: isCompact
        ) else {
            return nil
        }
        guard dismiss(
            drawer,
            preferences: &preferences,
            isCompact: isCompact
        ) else {
            return nil
        }
        return drawer
    }
}
