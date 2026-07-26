import NotionDIYCore

func runWorkspaceInteractionChecks() throws {
    var resizeSession = WorkspacePaneResizeSession()
    var savedPageTreeWidth = 236.0
    let savedAIWidth = 372.0

    resizeSession.update(.pageTree, width: 268)
    try check(
        resizeSession.effectiveWidth(for: .pageTree, savedWidth: savedPageTreeWidth) == 268,
        "An active page-tree drag should expose its transient width"
    )

    resizeSession.cancel(.pageTree)
    try check(
        resizeSession.transientWidth(for: .pageTree) == nil,
        "Conditional divider destruction should clear the active pane transient"
    )
    try check(savedPageTreeWidth == 236, "Cancelling a divider drag must not persist its width")
    try check(
        resizeSession.effectiveWidth(for: .pageTree, savedWidth: savedPageTreeWidth) == 236,
        "A cancelled divider should return to its saved width"
    )

    resizeSession.update(.pageTree, width: 252)
    resizeSession.update(.ai, width: 390)
    resizeSession.cancel(.pageTree)
    resizeSession.cancel(.pageTree)
    try check(
        resizeSession.transientWidth(for: .pageTree) == nil,
        "Repeated cancellation should remain idempotent"
    )
    try check(
        resizeSession.transientWidth(for: .ai) == 390,
        "Cancelling one divider must not clear the other pane transient"
    )

    let committedAIWidth = resizeSession.commit(.ai)
    try check(
        committedAIWidth != nil,
        "A normal divider end should produce a width to persist"
    )
    if let committedAIWidth {
        try check(committedAIWidth == 390, "A normal divider end should return its final width")
    }
    try check(
        resizeSession.transientWidth(for: .ai) == nil,
        "A normal divider commit should clear its transient before disappearance"
    )
    resizeSession.cancel(.ai)

    resizeSession.update(.pageTree, width: 260)
    if let committedPageTreeWidth = resizeSession.commit(.pageTree) {
        savedPageTreeWidth = committedPageTreeWidth
    }
    try check(savedPageTreeWidth == 260, "Only a normal divider commit should update the saved width")

    var compactPrototype = WorkspaceLayoutPreferences(
        mode: .prototype,
        compactPane: .preview,
        isFileTreeVisible: true,
        isPreviewUtilityVisible: true,
        pageTreeWidth: savedPageTreeWidth,
        aiWidth: savedAIWidth
    )
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: compactPrototype,
            isCompact: true
        ) == .fileTree,
        "Compact prototype should place File Tree above Preview utility"
    )
    try check(
        WorkspaceOverlayDismissalPolicy.dismiss(
            .fileTree,
            preferences: &compactPrototype,
            isCompact: true
        ),
        "Escape should dismiss the topmost compact File Tree"
    )
    try check(
        !WorkspaceOverlayDismissalPolicy.dismiss(
            .fileTree,
            preferences: &compactPrototype,
            isCompact: true
        ),
        "A duplicate internal/owner Escape path must not dismiss the next drawer"
    )
    try check(
        compactPrototype.isPreviewUtilityVisible,
        "Duplicate File Tree dismissal must preserve the underlying Preview utility"
    )
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: compactPrototype,
            isCompact: true
        ) == .previewUtility,
        "Preview utility should become topmost after File Tree closes"
    )

    var desktopPrototype = compactPrototype
    desktopPrototype.isFileTreeVisible = true
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: desktopPrototype,
            isCompact: false
        ) == .previewUtility,
        "Desktop File Tree is a pane, so Preview utility should be the only drawer"
    )

    var compactAIPrototype = desktopPrototype
    compactAIPrototype.compactPane = .ai
    compactAIPrototype.isFileTreeVisible = false
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: compactAIPrototype,
            isCompact: true
        ) == nil,
        "Hidden compact Preview must not expose a stale utility drawer"
    )

    var compactContent = WorkspaceLayoutPreferences(
        mode: .content,
        isFileTreeVisible: true,
        isContentAIVisible: true
    )
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: compactContent,
            isCompact: true
        ) == .contentAI,
        "Content AI should sit above compact File Tree"
    )
    try check(
        WorkspaceOverlayDismissalPolicy.dismiss(
            .contentAI,
            preferences: &compactContent,
            isCompact: true
        ),
        "Escape should dismiss Content AI first"
    )
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: compactContent,
            isCompact: true
        ) == .fileTree,
        "Compact File Tree should remain after Content AI closes"
    )

    var desktopContent = compactContent
    desktopContent.isContentAIVisible = true
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: desktopContent,
            isCompact: false
        ) == .contentAI,
        "Desktop content should treat File Tree as a pane and AI as the drawer"
    )

    var focusedPreview = desktopPrototype
    focusedPreview.focusTarget = .preview
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: focusedPreview,
            isCompact: false
        ) == .previewUtility,
        "Preview focus should retain its utility drawer"
    )
    focusedPreview.focusTarget = .ai
    try check(
        WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
            preferences: focusedPreview,
            isCompact: false
        ) == nil,
        "Non-Preview focus should hide every workspace drawer"
    )

    var exitGate = WorkspaceExitCommandGate()
    try check(exitGate.begin(), "The first Escape path should acquire the event gate")
    try check(!exitGate.begin(), "A second handler for the same Escape event should be ignored")
    exitGate.reset()
    try check(exitGate.begin(), "A later Escape event should be accepted after reset")
}
