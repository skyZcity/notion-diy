import Foundation

public enum WorkspaceMode: String, Codable, CaseIterable, Sendable {
    case prototype
    case content
}

public enum CompactPrototypePane: String, Codable, CaseIterable, Sendable {
    case ai
    case preview
}

public enum WorkspaceFocusTarget: String, Codable, Sendable {
    case pageTree
    case ai
    case preview
    case editor
}

public enum PreviewUtilitySection: String, Codable, CaseIterable, Sendable {
    case inspector
    case resources
}

public struct LegacyWorkspaceLayoutPreferences: Equatable, Sendable {
    public var pageTreeWidth: Double?
    public var aiWidth: Double?
    public var exclusivePaneRawValue: String?

    public init(
        pageTreeWidth: Double?,
        aiWidth: Double?,
        exclusivePaneRawValue: String?
    ) {
        self.pageTreeWidth = pageTreeWidth
        self.aiWidth = aiWidth
        self.exclusivePaneRawValue = exclusivePaneRawValue
    }
}

public struct WorkspaceLayoutPreferences: Equatable, Sendable {
    public static let currentVersion = 2
    public static let compactBreakpoint = 1100.0
    public static let defaultPageTreeWidth = 220.0
    public static let defaultAIWidth = 340.0

    private static let pageTreeRange = 200.0 ... 280.0
    private static let aiRange = 320.0 ... 420.0

    public var mode: WorkspaceMode
    public var compactPane: CompactPrototypePane
    public var isFileTreeVisible: Bool
    public var isContentAIVisible: Bool
    public var isPreviewUtilityVisible: Bool
    public var previewUtilitySection: PreviewUtilitySection
    public var pageTreeWidth: Double
    public var aiWidth: Double
    public var focusTarget: WorkspaceFocusTarget?

    public init(
        mode: WorkspaceMode = .prototype,
        compactPane: CompactPrototypePane = .preview,
        isFileTreeVisible: Bool = true,
        isContentAIVisible: Bool = false,
        isPreviewUtilityVisible: Bool = false,
        previewUtilitySection: PreviewUtilitySection = .inspector,
        pageTreeWidth: Double = WorkspaceLayoutPreferences.defaultPageTreeWidth,
        aiWidth: Double = WorkspaceLayoutPreferences.defaultAIWidth,
        focusTarget: WorkspaceFocusTarget? = nil
    ) {
        self.mode = mode
        self.compactPane = compactPane
        self.isFileTreeVisible = isFileTreeVisible
        self.isContentAIVisible = isContentAIVisible
        self.isPreviewUtilityVisible = isPreviewUtilityVisible
        self.previewUtilitySection = previewUtilitySection
        self.pageTreeWidth = pageTreeWidth
        self.aiWidth = aiWidth
        self.focusTarget = focusTarget
    }

    public func sanitized() -> Self {
        var copy = self
        copy.pageTreeWidth = copy.pageTreeWidth.isFinite
            ? min(max(copy.pageTreeWidth, Self.pageTreeRange.lowerBound), Self.pageTreeRange.upperBound)
            : Self.defaultPageTreeWidth
        copy.aiWidth = copy.aiWidth.isFinite
            ? min(max(copy.aiWidth, Self.aiRange.lowerBound), Self.aiRange.upperBound)
            : Self.defaultAIWidth
        return copy
    }

    public static func resolve(
        storedVersion: Int?,
        current: WorkspaceLayoutPreferences?,
        legacy: LegacyWorkspaceLayoutPreferences
    ) -> WorkspaceLayoutPreferences {
        if storedVersion == currentVersion, let current {
            return current.sanitized()
        }

        return WorkspaceLayoutPreferences(
            pageTreeWidth: legacy.pageTreeWidth ?? defaultPageTreeWidth,
            aiWidth: legacy.aiWidth ?? defaultAIWidth,
            focusTarget: legacy.exclusivePaneRawValue.flatMap(WorkspaceFocusTarget.init(rawValue:))
        ).sanitized()
    }
}
