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
}
