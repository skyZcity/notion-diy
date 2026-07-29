# P1 Workspace Unification Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the default four-equal-pane workspace with a responsive prototype/content workflow and migrate the three core surfaces onto a small, consistent native macOS design system.

**Architecture:** Put layout state and the v1→v2 migration in a pure `NotionDIYCore` value model so ModelChecks can verify compatibility. Keep `UserDefaults` I/O in `WorkspaceLayoutStore`, let `ProjectWorkspaceView` own responsive composition, and keep AI, Preview, and Editor business stores independent from their visual shells. Refactor shared SwiftUI chrome into focused components without changing project data, editor input synchronization, AI proposal semantics, or Design JSON parsing.

**Tech Stack:** Swift 6, SwiftUI/AppKit on macOS 15, `NotionDIYCore`, local `UserDefaults`, executable `NotionDIYModelChecks`; no new dependencies.

## Global Constraints

- The deployment target remains macOS 15.
- Use SwiftUI system controls, semantic colors, and system Material; do not add fake glass layers.
- Do not add dependencies.
- Do not change the `.notdiy` project format or add a project migration.
- Do not modify Design JSON schema, repair, decoding, or proposal semantics in P1.
- Do not modify the AppKit/SwiftUI text synchronization path in `BlockEditorRow` or `BlockEditorController`.
- The adaptive breakpoint is based on workspace container width, with compact layout below 1100pt.
- Spacing tokens are exactly 4, 8, 12, 16, and 24pt.
- Corner-radius tokens are exactly 8, 12, and 18pt.
- Control-height tokens are exactly 24, 28, and 32pt.
- New business UI must use semantic colors and design tokens rather than direct RGB/hex colors or new spacing/radius values.
- Preserve current page selection, AI draft, messages, pending proposals, editor state, and preview state while switching layout modes.
- Validate 1440×900 and approximately 900×700 in both light and dark appearance.
- Run `swift build`, `swift run NotionDIYModelChecks`, and `Scripts/check-app-launch.sh`.
- Preserve the user's unrelated `.tmp/` worktree content.

---

## File Map

### Create

- `Sources/NotionDIYCore/Domain/WorkspaceLayoutPreferences.swift` — pure layout state, bounds, v1→v2 migration, and sanitization.
- `Tests/NotionDIYModelChecks/WorkspaceLayoutPreferencesChecks.swift` — deterministic migration and sanitization checks.
- `Sources/NotionDIY/DesignSystem/WorkspaceComponents.swift` — pane, header, toolbar, drawer, feedback, metadata, and composer primitives.
- `Sources/NotionDIY/Features/AI/ChangeSetCardShell.swift` — shared ChangeSet visual state and card chrome.
- `docs/2026-07-26-p1-visual-checklist.md` — desktop/narrow and light/dark acceptance record.

### Modify

- `Tests/NotionDIYModelChecks/main.swift` — invoke layout preference checks.
- `Sources/NotionDIY/Features/Workspace/WorkspaceLayoutStore.swift` — read/write v2 layout preferences and legacy keys.
- `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift` — responsive prototype/content shell, drawers, toolbar, focus mode, and width tracking.
- `Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift` — closed spacing, radius, height, surface, typography, stroke, and status tokens.
- `Sources/NotionDIY/DesignSystem/LiquidGlass.swift` — consume tokens and restrict Material to elevated surfaces.
- `Sources/NotionDIY/Localization/L10n.swift` — English and Simplified Chinese workspace/drawer/menu copy.
- `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift` — shared pane header, status banner, and composer surface.
- `Sources/NotionDIY/Features/AI/ChangeSetCardView.swift` — retain block summaries while using the shared shell.
- `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift` — retain Design JSON metadata while using the shared shell.
- `Sources/NotionDIY/Features/AI/DesignHTMLChangeSetCardView.swift` — retain Design HTML metadata while using the shared shell.
- `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift` — compact toolbar, low-frequency menu, and Preview utility drawer.
- `Sources/NotionDIY/Features/Editor/BlockEditorView.swift` — shared editor header, pane surface, and empty state.
- `docs/2026-07-26-project-progress-and-optimization.md` — record P1 completion only after all automated and manual checks pass.

## Interfaces Used Across Tasks

```swift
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
    )
}

public struct WorkspaceLayoutPreferences: Equatable, Sendable {
    public static let currentVersion = 2
    public static let compactBreakpoint: Double = 1100
    public static let defaultPageTreeWidth: Double = 220
    public static let defaultAIWidth: Double = 340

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
        pageTreeWidth: Double = Self.defaultPageTreeWidth,
        aiWidth: Double = Self.defaultAIWidth,
        focusTarget: WorkspaceFocusTarget? = nil
    )

    public func sanitized() -> Self
    public static func resolve(
        storedVersion: Int?,
        current: Self?,
        legacy: LegacyWorkspaceLayoutPreferences
    ) -> Self
}
```

The UI tasks consume these app-level interfaces:

```swift
@MainActor
final class WorkspaceLayoutStore: ObservableObject {
    @Published private(set) var preferences: WorkspaceLayoutPreferences

    var mode: WorkspaceMode { get }
    var compactPane: CompactPrototypePane { get }
    var isFileTreeVisible: Bool { get }
    var isContentAIVisible: Bool { get }
    var isPreviewUtilityVisible: Bool { get }
    var previewUtilitySection: PreviewUtilitySection { get }
    var pageTreeWidth: Double { get }
    var aiWidth: Double { get }
    var focusTarget: WorkspaceFocusTarget? { get }

    func setMode(_ mode: WorkspaceMode)
    func setCompactPane(_ pane: CompactPrototypePane)
    func setFileTreeVisible(_ visible: Bool)
    func setContentAIVisible(_ visible: Bool)
    func showPreviewUtility(_ section: PreviewUtilitySection)
    func closePreviewUtility()
    func toggleFocus(_ target: WorkspaceFocusTarget)
    func clearFocus()
    func updatePageTreeWidth(_ width: Double)
    func updateAIWidth(_ width: Double)
}
```

---

### Task 1: Add Pure Layout Preferences and Migration Checks

**Files:**
- Create: `Sources/NotionDIYCore/Domain/WorkspaceLayoutPreferences.swift`
- Create: `Tests/NotionDIYModelChecks/WorkspaceLayoutPreferencesChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift:1-40`

**Interfaces:**
- Consumes: `Foundation`.
- Produces: `WorkspaceMode`, `CompactPrototypePane`, `WorkspaceFocusTarget`, `PreviewUtilitySection`, `LegacyWorkspaceLayoutPreferences`, and `WorkspaceLayoutPreferences.resolve(storedVersion:current:legacy:)`.

- [ ] **Step 1: Write migration checks before implementation**

Create `WorkspaceLayoutPreferencesChecks.swift` with exact cases for first migration, repeated load, bounds, corrupt values, and legacy focus mapping:

```swift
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
```

- [ ] **Step 2: Register the check and verify it fails**

Add this call after `runProjectModelChecks()` in `Tests/NotionDIYModelChecks/main.swift`:

```swift
try runWorkspaceLayoutPreferencesChecks()
```

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: compilation fails because the layout preference types do not exist.

- [ ] **Step 3: Implement the pure value model**

Create `WorkspaceLayoutPreferences.swift` using the interfaces in this plan. Apply these exact rules:

```swift
private static let pageTreeRange = 200.0 ... 280.0
private static let aiRange = 320.0 ... 420.0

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
```

`resolve` must return a sanitized current value only when `storedVersion == currentVersion` and `current != nil`. Otherwise it creates a prototype-mode value from legacy widths and maps only `pageTree`, `editor`, `preview`, and `ai` to focus targets.

- [ ] **Step 4: Run the focused and full checks**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`.

- [ ] **Step 5: Commit the independently testable migration model**

```bash
git add Sources/NotionDIYCore/Domain/WorkspaceLayoutPreferences.swift \
  Tests/NotionDIYModelChecks/WorkspaceLayoutPreferencesChecks.swift \
  Tests/NotionDIYModelChecks/main.swift
git commit -m "feat: add workspace layout v2 migration"
```

---

### Task 2: Replace Four-Pane Persistence and Build the Responsive Shell

**Files:**
- Modify: `Sources/NotionDIY/Features/Workspace/WorkspaceLayoutStore.swift:1-109`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift:43-326`
- Modify: `Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift:4-18`
- Modify: `Sources/NotionDIY/Localization/L10n.swift:64-304,325-565`

**Interfaces:**
- Consumes: all Task 1 layout preference types.
- Produces: the `WorkspaceLayoutStore` methods listed in “Interfaces Used Across Tasks”; responsive prototype/content composition; bindings later passed to `DesignPreviewPane`.

- [ ] **Step 1: Add bilingual workspace copy**

Add matching English and Simplified Chinese values:

```swift
"workspace.mode.prototype": "Prototype",
"workspace.mode.content": "Content",
"workspace.compact.ai": "AI",
"workspace.compact.preview": "Preview",
"workspace.fileTree.show": "Show File Tree",
"workspace.fileTree.hide": "Hide File Tree",
"workspace.ai.show": "Show AI",
"workspace.ai.hide": "Hide AI",
"workspace.preview.inspector": "Inspector",
"workspace.preview.resources": "Resources",
"workspace.more": "More",
"workspace.focus": "Focus",
"workspace.focus.exit": "Exit Focus",
```

```swift
"workspace.mode.prototype": "原型",
"workspace.mode.content": "内容",
"workspace.compact.ai": "AI",
"workspace.compact.preview": "预览",
"workspace.fileTree.show": "显示文件树",
"workspace.fileTree.hide": "隐藏文件树",
"workspace.ai.show": "显示 AI",
"workspace.ai.hide": "隐藏 AI",
"workspace.preview.inspector": "检查器",
"workspace.preview.resources": "资源",
"workspace.more": "更多",
"workspace.focus": "专注",
"workspace.focus.exit": "退出专注",
```

- [ ] **Step 2: Replace the store with a v2 adapter**

Import `NotionDIYCore`. Read current keys only when `layoutVersion == 2`; otherwise read legacy `pageTreeWidth`, `aiWidth`, and `exclusivePane`, call `WorkspaceLayoutPreferences.resolve`, and immediately persist the v2 fields.

Use a single update path so every mutation sanitizes and persists:

```swift
private func update(_ change: (inout WorkspaceLayoutPreferences) -> Void) {
    var next = preferences
    change(&next)
    preferences = next.sanitized()
    persist()
}

func setMode(_ mode: WorkspaceMode) {
    update {
        $0.mode = mode
        $0.focusTarget = nil
    }
}
```

Persist each v2 field under the existing `notiondiy.workspaceLayout.` prefix. Keep legacy keys readable but stop writing the four independent visibility flags.

- [ ] **Step 3: Add only the shell dimensions needed before the full token task**

Add:

```swift
static let compactBreakpoint: CGFloat = 1100
static let aiDrawerWidth: CGFloat = 340
static let previewUtilityWidth: CGFloat = 312
```

Do not add any other numeric UI constants in this task.

- [ ] **Step 4: Replace the four-pane body with mode-specific composition**

At the root of `OpenedProjectWorkspaceView`, use container width:

```swift
GeometryReader { geometry in
    let isCompact = geometry.size.width < WorkspaceChrome.compactBreakpoint
    workspaceContent(isCompact: isCompact)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
}
```

Implement these builders:

```swift
@ViewBuilder private func workspaceContent(isCompact: Bool) -> some View
@ViewBuilder private func prototypeWorkspace(isCompact: Bool) -> some View
@ViewBuilder private func contentWorkspace(isCompact: Bool) -> some View
@ViewBuilder private func focusedWorkspace(_ target: WorkspaceFocusTarget) -> some View
```

Desktop prototype mode uses page tree + AI + flexible Preview. Desktop content mode uses page tree + flexible Editor. Compact prototype mode uses a segmented `AI / Preview` picker and renders only the selected pane. Compact content mode renders only Editor. Compact file tree and content-mode AI are overlays, not extra `HSplitView` children.

- [ ] **Step 5: Keep stores stable while changing modes**

Construct `ProjectWorkspaceStore` and `AIChatStore` only in `OpenedProjectWorkspaceView.init`, as they are now. Do not use `.id(layout.mode)` or `.id(isCompact)` on AI, Preview, or Editor. Keep `.id(languageStore.language)` at the workspace level only.

- [ ] **Step 6: Replace the pane menu with mode and contextual controls**

Use a segmented `Picker` bound through `layout.setMode`. Keep project title, save status, and page title in navigation placement. The primary action group must expose:

- file tree toggle;
- compact AI/Preview picker only in compact prototype mode;
- content-mode AI toggle;
- focus/exit focus;

Keep the current Preview-local export and comparison controls in `DesignPreviewPane` until Task 5 moves them into its “More” menu.

Map save failure color to a semantic token rather than `.red`.

- [ ] **Step 7: Simplify width tracking**

Remove `preview` from `PaneWidthTracker.Pane`; Preview is flexible and no longer persists a width. Track and flush only page tree and AI widths through `updatePageTreeWidth` and `updateAIWidth`.

- [ ] **Step 8: Build and run model checks**

Run:

```bash
swift build
swift run NotionDIYModelChecks
```

Expected: build succeeds with no new repository warnings; `Model checks passed`.

- [ ] **Step 9: Manually exercise state preservation**

Launch the app, type an unsent AI draft, switch prototype/content modes, resize across 1100pt, and return to AI.

Expected: the draft, selected page, messages, and pending proposal remain unchanged; the narrow layout shows only AI or Preview.

- [ ] **Step 10: Commit the new workspace skeleton**

```bash
git add Sources/NotionDIY/Features/Workspace/WorkspaceLayoutStore.swift \
  Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift \
  Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift \
  Sources/NotionDIY/Localization/L10n.swift
git commit -m "feat: add responsive prototype and content modes"
```

---

### Task 3: Establish the Closed Design Tokens and Shared Workspace Components

**Files:**
- Modify: `Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift:4-18`
- Modify: `Sources/NotionDIY/DesignSystem/LiquidGlass.swift:1-53`
- Create: `Sources/NotionDIY/DesignSystem/WorkspaceComponents.swift`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`

**Interfaces:**
- Consumes: responsive shell from Task 2.
- Produces: `WorkspacePane`, `PaneHeader`, `PaneToolbar`, `WorkspaceOverlayDrawer`, `InspectorSection`, `StatusBanner`, `WorkspaceEmptyState`, `ComposerSurface`, and `MetadataRow`.

- [ ] **Step 1: Expand `WorkspaceChrome` into closed token namespaces**

Use exact token names and values:

```swift
enum WorkspaceChrome {
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
    }

    enum Radius {
        static let control: CGFloat = 8
        static let card: CGFloat = 12
        static let panel: CGFloat = 18
    }

    enum ControlHeight {
        static let compact: CGFloat = 24
        static let regular: CGFloat = 28
        static let prominent: CGFloat = 32
    }
}
```

Add semantic surface colors (`window`, `sidebar`, `content`, `canvas`, `elevated`, `selected`), typography roles (`paneTitle`, `sectionTitle`, `body`, `caption`, `code`), and stroke/status colors (`separator`, `focused`, `selected`, `success`, `warning`, `destructive`). Retain compatibility aliases for `spacingXS`, `spacingS`, and `spacingM` so untouched surfaces continue compiling; all code changed by Tasks 3–6 must use the nested tokens.

- [ ] **Step 2: Implement shared components with narrow responsibilities**

Create these declarations in `WorkspaceComponents.swift`:

```swift
enum WorkspacePaneSurface {
    case sidebar
    case content
    case canvas
}

struct WorkspacePane<Content: View>: View {
    let surface: WorkspacePaneSurface
    let content: Content
    init(surface: WorkspacePaneSurface, @ViewBuilder content: () -> Content)
}

struct PaneHeader<Actions: View>: View {
    let title: String
    let subtitle: String?
    let actions: Actions
    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder actions: () -> Actions
    )
}

struct PaneToolbar<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content)
}

struct WorkspaceOverlayDrawer<Content: View>: View {
    let edge: Edge
    let width: CGFloat
    let onClose: () -> Void
    let content: Content
    init(
        edge: Edge,
        width: CGFloat,
        onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    )
}

enum WorkspaceStatusTone {
    case info
    case success
    case warning
    case destructive
}

struct StatusBanner: View {
    let message: String
    let tone: WorkspaceStatusTone
}

struct InspectorSection<Content: View>: View {
    let title: String
    @Binding var isExpanded: Bool
    let content: Content
    init(
        title: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    )
}

struct WorkspaceEmptyState: View {
    let systemImage: String
    let title: String
    let message: String?
    let actionTitle: String?
    let action: (() -> Void)?
}

struct ComposerSurface<Content: View>: View {
    let isFocused: Bool
    let content: Content
    init(isFocused: Bool, @ViewBuilder content: () -> Content)
}

struct MetadataRow: View {
    let label: String
    let value: String
}
```

Add `InspectorSection`, `WorkspaceEmptyState`, `ComposerSurface`, and `MetadataRow` using the token set. Make drawer overlays dismissible by `Esc` through `.onExitCommand(perform: onClose)`.

- [ ] **Step 3: Update Material containers**

Refactor `GlassPanel`, `ChromeCard`, and `IconPill` to use token radii, spacing, typography, and strokes. Material remains limited to elevated panel/card/composer/drawer surfaces. Fallback uses the semantic elevated/content surface.

- [ ] **Step 4: Migrate the workspace shell to primitives**

Wrap page tree, AI, Preview, and Editor with `WorkspacePane`. Replace local overlay chrome in Task 2 with `WorkspaceOverlayDrawer`. Ensure the drawer overlay includes a semantic shadow and separator but does not alter the underlying pane frame.

- [ ] **Step 5: Verify token usage and compile**

Run:

```bash
rg -n "Color\\(red:|Color\\(white:|#[0-9A-Fa-f]{6}|cornerRadius: (6|10|14)|spacing: (2|3|6|10|14|18)" \
  Sources/NotionDIY/DesignSystem \
  Sources/NotionDIY/Features/Workspace
swift build
```

Expected: the search returns no newly introduced business chrome values in the touched workspace/design-system code; build succeeds.

- [ ] **Step 6: Commit the design-system foundation**

```bash
git add Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift \
  Sources/NotionDIY/DesignSystem/LiquidGlass.swift \
  Sources/NotionDIY/DesignSystem/WorkspaceComponents.swift \
  Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift
git commit -m "feat: add unified workspace components"
```

---

### Task 4: Merge ChangeSet Chrome and Migrate the AI Surface

**Files:**
- Create: `Sources/NotionDIY/Features/AI/ChangeSetCardShell.swift`
- Modify: `Sources/NotionDIY/Features/AI/ChangeSetCardView.swift:17-80`
- Modify: `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift:18-90`
- Modify: `Sources/NotionDIY/Features/AI/DesignHTMLChangeSetCardView.swift:17-83`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift:938-1260`

**Interfaces:**
- Consumes: `PaneHeader`, `StatusBanner`, `ComposerSurface`, `MetadataRow`, and design tokens.
- Produces: `ChangeSetCardVisualState` and `ChangeSetCardShell`; visually unified AI pane with unchanged `AIChatStore` behavior.

- [ ] **Step 1: Create the shared ChangeSet shell**

Use:

```swift
enum ChangeSetCardVisualState {
    case pending
    case applied
    case dismissed
    case blocked
}

struct ChangeSetCardShell<Details: View>: View {
    let title: String
    let state: ChangeSetCardVisualState
    let canApply: Bool
    let applyTitle: String
    let dismissTitle: String
    let appliedTitle: String
    let dismissedTitle: String
    let blockedMessage: String
    let onApply: () -> Void
    let onDismiss: () -> Void
    let details: Details

    init(
        title: String,
        state: ChangeSetCardVisualState,
        canApply: Bool,
        applyTitle: String,
        dismissTitle: String,
        appliedTitle: String,
        dismissedTitle: String,
        blockedMessage: String,
        onApply: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        @ViewBuilder details: () -> Details
    )
}
```

The shell owns card background, title, status icon, action row, disabled apply behavior, and blocked warning. It must not know page IDs or proposal model types.

- [ ] **Step 2: Convert the three cards to adapters**

Each card maps its existing status to `ChangeSetCardVisualState`, computes its current `canApply`, passes its existing localized strings, and supplies only its unique detail content.

Keep these unique details unchanged:

- block operation summaries and 60-character truncation;
- Design create/replace mode, document name, and node count;
- HTML proposal name and savable note.

Remove each file's duplicate `statusLabel`, action row, warning color, and `ChromeCard` wrapper.

- [ ] **Step 3: Migrate the AI pane header and error state**

Replace the local header with:

```swift
PaneHeader(
    title: L10n.tr("ai.title"),
    subtitle: contextHint
) {
    EmptyView()
}
```

Replace the error banner surface with `StatusBanner(message:tone:)`, while keeping the “Open AI Settings” button immediately below it when `store.needsSettings` is true.

- [ ] **Step 4: Migrate the composer without changing input behavior**

Use `ComposerSurface(isFocused:)` around the existing `TextEditor`, empty-draft hint, dual-design, send, and stop controls. Preserve:

- `⌘↩` send shortcut;
- stop behavior;
- focus binding;
- draft trimming;
- disabled send behavior;
- accessibility labels;
- minimum/maximum editor height.

- [ ] **Step 5: Build and run existing proposal checks**

Run:

```bash
swift build
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`; no changes to ChangeSet validation or application behavior.

- [ ] **Step 6: Manually check all card states**

Display or exercise pending, blocked-page, applied, and dismissed cards for block, Design JSON, and Design HTML proposals.

Expected: all three use the same shell; unique metadata remains visible; apply is disabled only under the existing conditions.

- [ ] **Step 7: Commit the AI surface migration**

```bash
git add Sources/NotionDIY/Features/AI/ChangeSetCardShell.swift \
  Sources/NotionDIY/Features/AI/ChangeSetCardView.swift \
  Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift \
  Sources/NotionDIY/Features/AI/DesignHTMLChangeSetCardView.swift \
  Sources/NotionDIY/Features/Prototype/AIChatPanel.swift
git commit -m "refactor: unify AI proposal surfaces"
```

---

### Task 5: Move Preview Inspector and Resources into an Overlay Drawer

**Files:**
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift:5-210,500-760,1010-1220`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

**Interfaces:**
- Consumes: `PreviewUtilitySection`, `WorkspaceOverlayDrawer`, `PaneHeader`, `PaneToolbar`, `InspectorSection`, `WorkspaceEmptyState`, and layout-store bindings.
- Produces: `DesignPreviewPane` initializer bindings for utility visibility/section and a non-resizing Preview drawer.

- [ ] **Step 1: Add Preview drawer inputs**

Change the initializer surface to:

```swift
struct DesignPreviewPane: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @ObservedObject var chatStore: AIChatStore
    @Binding var isUtilityDrawerPresented: Bool
    @Binding var utilitySection: PreviewUtilitySection
    @StateObject private var previewDeviceState = PreviewDeviceState()
}
```

Update every construction in `ProjectWorkspaceView` with bindings that call `layout.showPreviewUtility(_:)` and `layout.closePreviewUtility()`.

```swift
DesignPreviewPane(
    store: store,
    chatStore: chatStore,
    isUtilityDrawerPresented: Binding(
        get: { layout.isPreviewUtilityVisible },
        set: { presented in
            if presented {
                layout.showPreviewUtility(layout.previewUtilitySection)
            } else {
                layout.closePreviewUtility()
            }
        }
    ),
    utilitySection: Binding(
        get: { layout.previewUtilitySection },
        set: { layout.showPreviewUtility($0) }
    )
)
```

- [ ] **Step 2: Replace the top toolbar**

Use `PaneHeader` for title/subtitle and `PaneToolbar` for:

- device segmented picker;
- edit/play segmented picker;
- Inspector button;
- Resources button;
- one `Menu(L10n.tr("workspace.more"))`.

Move HTML export, review-pack export, SwiftUI export, React export, and dual JSON/HTML comparison into the menu. Preserve every existing disabled condition and action closure.

- [ ] **Step 3: Remove the permanent 280pt resource sidebar**

Change `designState(_:)` from the current `HStack` with `designResourcesSidebar` into the flexible canvas only. Reuse the existing token, number-token, component, project-library, and inspector builders inside a trailing `WorkspaceOverlayDrawer(width: WorkspaceChrome.previewUtilityWidth)`.

Drawer body:

```swift
Picker("", selection: $utilitySection) {
    Text(L10n.tr("workspace.preview.inspector"))
        .tag(PreviewUtilitySection.inspector)
    Text(L10n.tr("workspace.preview.resources"))
        .tag(PreviewUtilitySection.resources)
}
.pickerStyle(.segmented)
```

Inspector section renders node fields. Resources renders tokens, number tokens, components, and project library.

- [ ] **Step 4: Define selection and close behavior**

Add this private state model next to `PreviewDeviceState`:

```swift
private enum PreviewUtilityGroup: CaseIterable, Hashable {
    case inspector
    case colorTokens
    case numberTokens
    case components
    case projectLibrary
}
```

Store `expandedUtilityGroups` on `PreviewDeviceState`, initialized to every case, and create `Binding<Bool>` values that insert/remove a group. Pass those bindings to `InspectorSection` so page changes do not reset disclosure state.

On page change:

```swift
clearDesignNodeSelection()
isUtilityDrawerPresented = false
```

Closing with `Esc` sets only `isUtilityDrawerPresented = false`; it does not clear the selected node. When no node is selected, render `WorkspaceEmptyState` with localized “Select an element to inspect” copy.

- [ ] **Step 5: Replace local card/group chrome**

Use `InspectorSection` for node properties and resource groups. Replace modified spacing/radius/font values with tokens. Do not change commit callbacks such as `commitInspectorGeometry()`, `commitInspectorStyle()`, or `commitInspectorInteraction()`.

- [ ] **Step 6: Verify Preview behavior**

Run:

```bash
swift build
swift run NotionDIYModelChecks
```

Then manually verify device switching, edit/play mode, node selection, geometry/style edits, resources, each export, dual comparison, and `Esc`.

Expected: opening/closing the utility drawer does not change the canvas frame or preview device scale.

- [ ] **Step 7: Commit the Preview migration**

```bash
git add Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift \
  Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift \
  Sources/NotionDIY/Localization/L10n.swift
git commit -m "refactor: move preview tools into overlay drawer"
```

---

### Task 6: Migrate the Editor Outer Surface without Touching Text Synchronization

**Files:**
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorView.swift:31-184,390-466`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`

**Interfaces:**
- Consumes: `WorkspacePane`, `PaneHeader`, `StatusBanner`, `WorkspaceEmptyState`, and design tokens.
- Produces: unified Editor outer surface while preserving all controller and AppKit bridge behavior.

- [ ] **Step 1: Remove the editor-wide Glass panel**

Keep database, issue, document, and no-selection branches, but use a native content surface:

```swift
WorkspacePane(surface: .content) {
    Group {
        if store.selectedPageIsDatabase {
            DatabaseTableView(store: store)
        } else if let pageID = store.selectedPageID, let issue = store.selectedPageIssue {
            BlockStructurePreview(
                pageID: pageID,
                pageTitle: store.selectedPageTitle,
                document: nil,
                issue: issue
            )
        } else if let document = store.selectedPageDocument {
            editorContent(for: document)
        } else {
            editorEmptyState
        }
    }
}
```

- [ ] **Step 2: Replace the local editor header**

Use:

```swift
PaneHeader(
    title: store.selectedPageTitle ?? L10n.tr("workspace.pane.editor"),
    subtitle: L10n.tr("editor.subtitle")
) {
    EmptyView()
}
```

Use `WorkspaceEmptyState` for no selected page, missing page document, and empty block list. Preserve the existing “create first paragraph” action.

- [ ] **Step 3: Tokenize only the changed editor chrome**

Replace modified outer VStack spacing, header padding, empty-state spacing, and content padding with `WorkspaceChrome` tokens. Do not alter numeric constants used for caret geometry, popover positioning, row hit-testing, drag/drop, or scroll targeting.

- [ ] **Step 4: Prove the text path is untouched**

Run:

```bash
git diff -- Sources/NotionDIY/Features/Editor/BlockEditorController.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorRow.swift
```

Expected: no diff.

- [ ] **Step 5: Run build and editor checks**

Run:

```bash
swift build
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`.

- [ ] **Step 6: Manually verify editor behavior**

Exercise input, selection, bold/italic/code, page mention, slash menu, link editor, drag/drop, undo, redo, search focus, and mode switching.

Expected: content mode changes only the outer visual surface; all editing behavior matches the P0 baseline.

- [ ] **Step 7: Commit the Editor surface migration**

```bash
git add Sources/NotionDIY/Features/Editor/BlockEditorView.swift \
  Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift
git commit -m "refactor: unify editor workspace surface"
```

---

### Task 7: Complete the Visual Matrix and Record P1 Progress

**Files:**
- Create: `docs/2026-07-26-p1-visual-checklist.md`
- Modify: `docs/2026-07-26-project-progress-and-optimization.md:482-499,545-578`

**Interfaces:**
- Consumes: completed Tasks 1–6.
- Produces: evidence-backed P1 completion record; no runtime API.

- [ ] **Step 1: Run the full automated gate**

Run:

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
git diff --check
```

Expected:

- build succeeds without new repository warnings;
- `Model checks passed`;
- launch check succeeds;
- no whitespace errors.

- [ ] **Step 2: Audit touched UI for new hardcoded chrome**

Run:

```bash
git diff 9b59ec9 -- \
  Sources/NotionDIY/DesignSystem \
  Sources/NotionDIY/Features/Workspace \
  Sources/NotionDIY/Features/AI \
  Sources/NotionDIY/Features/Prototype/AIChatPanel.swift \
  Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorView.swift
```

Review every added `Color`, `spacing:`, `padding`, and `cornerRadius` expression. Replace business chrome additions with the closed tokens; keep only documented geometry values such as the 1100pt breakpoint and 340/312pt drawer widths.

- [ ] **Step 3: Create the acceptance checklist before marking anything complete**

Write `docs/2026-07-26-p1-visual-checklist.md` with a table containing these rows:

```markdown
| Size | Appearance | Prototype mode | Content mode | Drawers | Result |
|---|---|---|---|---|---|
| 1440×900 | Light | File tree + AI + Preview | File tree + Editor | AI + Preview utility | Pending |
| 1440×900 | Dark | File tree + AI + Preview | File tree + Editor | AI + Preview utility | Pending |
| ~900×700 | Light | AI/Preview single-pane | Editor | File tree + AI + Preview utility | Pending |
| ~900×700 | Dark | AI/Preview single-pane | Editor | File tree + AI + Preview utility | Pending |
```

Include separate checkboxes for AI proposal states, Preview tools/exports, Editor behavior, persistence migration, keyboard close, and idle CPU.

- [ ] **Step 4: Perform the four visual passes**

For each row:

1. set the window to the target size;
2. switch to the target appearance;
3. verify there is no clipped toolbar content or horizontal pane compression;
4. exercise mode, compact pane, file tree, AI drawer, Preview utility drawer, and focus mode;
5. record `Pass` only after the whole row succeeds.

Expected desktop hierarchy: page tree around 220pt, AI around 340pt, Preview receives remaining space. Expected compact hierarchy: file tree is not permanent and only one of AI/Preview is visible.

- [ ] **Step 5: Verify migration and idle CPU**

Package the app and isolate its preferences from the user's real domain:

```bash
Scripts/package-app.sh --debug
p1_prefs_root="$(mktemp -d /tmp/notiondiy-p1-prefs.XXXXXX)"
CFFIXED_USER_HOME="$p1_prefs_root" defaults write city.skyz.NotionDIY notiondiy.workspaceLayout.pageTreeVisible -bool true
CFFIXED_USER_HOME="$p1_prefs_root" defaults write city.skyz.NotionDIY notiondiy.workspaceLayout.editorVisible -bool true
CFFIXED_USER_HOME="$p1_prefs_root" defaults write city.skyz.NotionDIY notiondiy.workspaceLayout.previewVisible -bool true
CFFIXED_USER_HOME="$p1_prefs_root" defaults write city.skyz.NotionDIY notiondiy.workspaceLayout.aiVisible -bool true
CFFIXED_USER_HOME="$p1_prefs_root" defaults write city.skyz.NotionDIY notiondiy.workspaceLayout.pageTreeWidth -float 236
CFFIXED_USER_HOME="$p1_prefs_root" defaults write city.skyz.NotionDIY notiondiy.workspaceLayout.aiWidth -float 372
CFFIXED_USER_HOME="$p1_prefs_root" defaults write city.skyz.NotionDIY notiondiy.workspaceLayout.exclusivePane -string preview
CFFIXED_USER_HOME="$p1_prefs_root" dist/NotionDIY.app/Contents/MacOS/NotionDIY
```

On first launch verify prototype mode, preserved 236/372 widths, and Preview focus. Change to content mode, quit cleanly, then launch the same command again and verify content mode remains; this proves migration did not repeat.

Open the same reference project used for the P0 smoke check, wait at least three seconds after it becomes interactive, and record process CPU with:

```bash
ps -o %cpu= -p "$(pgrep -x NotionDIY | head -1)"
```

Pass threshold is below 10%.

- [ ] **Step 6: Update project progress only from recorded evidence**

In `docs/2026-07-26-project-progress-and-optimization.md`:

- mark P1 complete;
- summarize the new prototype/content layout;
- link the visual checklist;
- record the exact automated command results;
- retain P2 JSON contract work as the next priority.

Do not mark P2 items complete.

- [ ] **Step 7: Run the final regression gate after documentation edits**

Run:

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
git status --short
```

Expected: all commands pass; only intended P1 files and the user's pre-existing `.tmp/` remain visible.

- [ ] **Step 8: Commit the evidence and progress update**

```bash
git add docs/2026-07-26-p1-visual-checklist.md \
  docs/2026-07-26-project-progress-and-optimization.md
git commit -m "docs: record P1 workspace validation"
```

---

## Final Review Checklist

- [ ] Default project entry shows prototype mode, not four equal panes.
- [ ] Desktop prototype mode is file tree + AI + flexible Preview.
- [ ] Compact prototype mode renders only AI or Preview.
- [ ] Content mode is file tree + Editor with optional AI overlay.
- [ ] Preview Inspector/resources are a 300–320pt overlay and do not resize the canvas.
- [ ] `Esc` closes drawers without losing unrelated state.
- [ ] Legacy layout preferences migrate exactly once.
- [ ] Shared tokens and components cover all newly changed business chrome.
- [ ] All three ChangeSet card types use `ChangeSetCardShell`.
- [ ] AI behavior, Preview behavior, and Editor behavior match the pre-P1 baseline.
- [ ] No Design JSON parsing work is mixed into P1.
- [ ] Automated gates and all four visual matrix rows pass before P1 is declared complete.
