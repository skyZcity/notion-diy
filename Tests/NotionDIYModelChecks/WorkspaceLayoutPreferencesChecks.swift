import NotionDIYCore

func runWorkspaceLayoutPreferencesChecks() throws {
    let legacy = LegacyWorkspaceLayoutPreferences(
        pageTreeWidth: 236,
        aiWidth: 372,
        exclusivePaneRawValue: "preview"
    )
    let migrated = WorkspaceLayoutPreferences.resolve(
        storedVersion: nil,
        current: nil,
        legacy: legacy
    )
    try check(migrated.mode == .prototype, "Legacy layouts should migrate to prototype mode")
    try check(migrated.pageTreeWidth == 236, "Migration should preserve a reasonable page-tree width")
    try check(migrated.aiWidth == 372, "Migration should preserve a reasonable AI width")
    try check(migrated.focusTarget == .preview, "Legacy preview-exclusive state should become preview focus")

    var current = migrated
    current.mode = .content
    current.compactPane = .ai
    current.isContentAIVisible = true
    let reloaded = WorkspaceLayoutPreferences.resolve(
        storedVersion: WorkspaceLayoutPreferences.currentVersion,
        current: current,
        legacy: legacy
    )
    try check(reloaded == current, "A v2 layout must not be migrated again")

    var invalid = current
    invalid.pageTreeWidth = -20
    invalid.aiWidth = .infinity
    let sanitized = invalid.sanitized()
    try check(sanitized.pageTreeWidth == 200, "Page-tree width should clamp to 200pt")
    try check(sanitized.aiWidth == WorkspaceLayoutPreferences.defaultAIWidth, "Non-finite AI width should reset")

    let unknownFocus = WorkspaceLayoutPreferences.resolve(
        storedVersion: nil,
        current: nil,
        legacy: LegacyWorkspaceLayoutPreferences(
            pageTreeWidth: 220,
            aiWidth: 340,
            exclusivePaneRawValue: "unknown"
        )
    )
    try check(unknownFocus.focusTarget == nil, "Unknown legacy exclusive panes should be cleared")

    let desktopPrototype = WorkspaceDesktopLayoutPolicy.allocation(
        containerWidth: 1_405,
        mode: .prototype,
        isFileTreeVisible: true,
        pageTreeWidth: 236,
        aiWidth: 372
    )
    try check(desktopPrototype.pageTreeWidth == 236, "Desktop layout should preserve the saved page-tree width")
    try check(desktopPrototype.aiWidth == 372, "Desktop layout should preserve the saved AI width")
    try check(
        desktopPrototype.mainWidth
            == 1_405 - 236 - 372 - (2 * WorkspaceDesktopLayoutPolicy.dividerWidth),
        "Desktop Preview should receive the remaining width"
    )

    try check(
        WorkspaceDesktopLayoutPolicy.usesCompactLayout(containerWidth: 1_099),
        "A window below the breakpoint should use compact layout"
    )
    try check(
        !WorkspaceDesktopLayoutPolicy.usesCompactLayout(containerWidth: 1_100),
        "The breakpoint itself should retain desktop layout"
    )
    let breakpointPrototype = WorkspaceDesktopLayoutPolicy.allocation(
        containerWidth: 1_100,
        mode: .prototype,
        isFileTreeVisible: true,
        pageTreeWidth: 280,
        aiWidth: 420
    )
    try check(
        breakpointPrototype.mainWidth >= WorkspaceDesktopLayoutPolicy.minimumMainWidth,
        "Desktop Preview should keep its minimum width at the compact breakpoint"
    )

    try check(
        WorkspaceDesktopLayoutPolicy.resizedWidth(
            pane: .pageTree,
            startingWidth: 236,
            translation: -1_000
        ) == 200,
        "Page-tree divider drag should clamp to its minimum"
    )
    try check(
        WorkspaceDesktopLayoutPolicy.resizedWidth(
            pane: .pageTree,
            startingWidth: 236,
            translation: 1_000
        ) == 280,
        "Page-tree divider drag should clamp to its maximum"
    )
    try check(
        WorkspaceDesktopLayoutPolicy.resizedWidth(
            pane: .ai,
            startingWidth: 372,
            translation: -1_000
        ) == 320,
        "AI divider drag should clamp to its minimum"
    )
    try check(
        WorkspaceDesktopLayoutPolicy.resizedWidth(
            pane: .ai,
            startingWidth: 372,
            translation: 1_000
        ) == 420,
        "AI divider drag should clamp to its maximum"
    )

    let prototypeWithoutTree = WorkspaceDesktopLayoutPolicy.allocation(
        containerWidth: 1_405,
        mode: .prototype,
        isFileTreeVisible: false,
        pageTreeWidth: 236,
        aiWidth: 372
    )
    try check(prototypeWithoutTree.pageTreeWidth == nil, "Hidden page tree should consume no desktop width")
    try check(prototypeWithoutTree.aiWidth == 372, "Prototype mode should retain the AI sidebar")
    try check(prototypeWithoutTree.dividerCount == 1, "One visible sidebar should produce one divider")

    let contentWithTree = WorkspaceDesktopLayoutPolicy.allocation(
        containerWidth: 1_405,
        mode: .content,
        isFileTreeVisible: true,
        pageTreeWidth: 236,
        aiWidth: 372
    )
    try check(contentWithTree.pageTreeWidth == 236, "Content mode should retain the visible page tree")
    try check(contentWithTree.aiWidth == nil, "Content mode AI should remain an overlay")
    try check(contentWithTree.dividerCount == 1, "Content mode should have one divider with the tree visible")

    let contentWithoutTree = WorkspaceDesktopLayoutPolicy.allocation(
        containerWidth: 1_405,
        mode: .content,
        isFileTreeVisible: false,
        pageTreeWidth: 236,
        aiWidth: 372
    )
    try check(contentWithoutTree.pageTreeWidth == nil, "Hidden content tree should consume no width")
    try check(contentWithoutTree.aiWidth == nil, "Hidden content sidebars should consume no width")
    try check(contentWithoutTree.mainWidth == 1_405, "Editor should fill a sidebar-free desktop")

    try check(
        WorkspaceDesktopLayoutPolicy.persistedWidth(
            pane: .pageTree,
            proposedWidth: 351,
            origin: .systemLayout
        ) == nil,
        "System layout and window resizing must not persist pane widths"
    )
    try check(
        WorkspaceDesktopLayoutPolicy.persistedWidth(
            pane: .ai,
            proposedWidth: 351,
            origin: .dividerInteraction
        ) == 351,
        "Only explicit divider interaction should produce a persisted width"
    )
}
