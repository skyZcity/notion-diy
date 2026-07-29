# P0 Stability Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eliminate the block-editor main-thread feedback loop, make AI JSON recovery observable and opt-in for payload dumps, and remove actionable Swift concurrency/compiler warnings.

**Architecture:** Keep AppKit rendering details inside `BlockTextInput`, but move semantic rich-text comparison into `NotionDIYEditor` so it can be exercised by ModelChecks. Treat programmatic NSTextView writes as a transaction that suppresses delegate callbacks. Extend JSON parsing with a result object that reports whether input was strict or recovered and which recovery stage succeeded, while preserving the existing `parseObject` compatibility API.

**Tech Stack:** Swift 6, SwiftUI, AppKit `NSTextView`, SwiftPM, existing `NotionDIYModelChecks`

## Global Constraints

- Preserve `.notdiy` project compatibility; no storage schema changes.
- Do not add third-party dependencies.
- Do not change the workspace pane layout in P0.
- Keep IME, selection, mention snapshots, formatting, undo, and redo behavior intact.
- Failed AI arguments must not be written to disk unless `NOTIONDIY_DUMP_TOOL_ARGS=1`.
- Build with `swift build`.
- Run checks with `swift run NotionDIYModelChecks`; do not use `swift test`.
- Validate the packaged app with one desktop-sized window and one narrow window.
- Do not stage or commit unrelated files.

---

### Task 1: Rich-text semantic comparison regression

**Files:**
- Modify: `Sources/NotionDIYEditor/RichTextCodec.swift`
- Modify: `Sources/NotionDIYEditor/RichTextCodecChecks.swift`

**Interfaces:**
- Consumes: `RichTextCodec.richText(from:preferSnapshots:)`
- Produces: `RichTextCodec.semanticallyMatches(_:target:) -> Bool`

- [x] **Step 1: Add failing semantic-match checks**

Add these calls to `runRichTextCodecChecks()`:

```swift
checkSemanticMatchIgnoresPresentationAttributes()
checkSemanticMatchDetectsTextAndMarkChanges()
```

Add checks that build a `RichText` containing bold and mention marks, encode it with a live mention title, then add presentation-only foreground/background/font attributes to a mutable copy:

```swift
private func checkSemanticMatchIgnoresPresentationAttributes() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000904")!
    let rich = RichText(
        plain: "Bold Old",
        marks: [
            TextMark(type: .bold, start: 0, end: 4),
            TextMark(type: .mention, start: 5, end: 8, pageID: pageID)
        ]
    )
    let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    let attributed = NSMutableAttributedString(
        attributedString: RichTextCodec.attributedString(
            from: rich,
            baseFont: font,
            liveTitles: [pageID: "New"]
        )
    )
    attributed.addAttribute(
        .foregroundColor,
        value: NSColor.labelColor,
        range: NSRange(location: 0, length: attributed.length)
    )
    precondition(RichTextCodec.semanticallyMatches(attributed, target: rich))
}

private func checkSemanticMatchDetectsTextAndMarkChanges() {
    let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    let target = RichText(
        plain: "Bold",
        marks: [TextMark(type: .bold, start: 0, end: 4)]
    )
    let differentText = NSAttributedString(
        string: "Other",
        attributes: [.font: font]
    )
    let missingMark = NSAttributedString(
        string: "Bold",
        attributes: [.font: font]
    )
    precondition(!RichTextCodec.semanticallyMatches(differentText, target: target))
    precondition(!RichTextCodec.semanticallyMatches(missingMark, target: target))
}
```

- [x] **Step 2: Run checks to verify compilation fails**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: compilation fails because `RichTextCodec.semanticallyMatches` does not exist.

- [x] **Step 3: Implement semantic comparison**

Add to `RichTextCodec`:

```swift
public static func semanticallyMatches(
    _ attributed: NSAttributedString,
    target: RichText
) -> Bool {
    richText(from: attributed, preferSnapshots: true)
        == RichTextEditing.normalize(target)
}
```

- [x] **Step 4: Run checks to verify they pass**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`.

---

### Task 2: Suppress programmatic NSTextView feedback

**Files:**
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorRow.swift`
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift`

**Interfaces:**
- Consumes: `RichTextCodec.semanticallyMatches(_:target:)`
- Produces: `BlockTextInput.Coordinator.isApplyingModelUpdate`

- [x] **Step 1: Add a coordinator transaction flag**

Add to `BlockTextInput.Coordinator`:

```swift
var isApplyingModelUpdate = false

func applyingModelUpdate(_ body: () -> Void) {
    isApplyingModelUpdate = true
    defer { isApplyingModelUpdate = false }
    body()
}
```

- [x] **Step 2: Guard delegate callbacks**

At the start of `textDidChange` and `textViewDidChangeSelection`, add:

```swift
guard !isApplyingModelUpdate else { return }
```

- [x] **Step 3: Stop resetting rich-text fonts during every update**

In `updateNSView`, only assign `textView.font` for plain-text blocks:

```swift
if !isRichText {
    let font = preferredFont()
    if textView.font != font {
        textView.font = font
    }
}
```

The rich-text path receives fonts through `RichTextCodec.attributedString`.

- [x] **Step 4: Wrap model writes and use semantic comparison**

Replace the rich-text replacement branch with:

```swift
if !RichTextCodec.semanticallyMatches(textView.attributedString(), target: richText) {
    let selected = textView.selectedRanges
    context.coordinator.applyingModelUpdate {
        textView.textStorage?.setAttributedString(
            RichTextCodec.attributedString(
                from: richText,
                baseFont: preferredFont(),
                liveTitles: mentionLiveTitles
            )
        )
        textView.selectedRanges = selected
    }
}
```

Wrap the plain-text `textView.string` and `selectedRanges` assignments in the same transaction.

- [x] **Step 5: Avoid publishing equal controller state**

Update controller methods:

```swift
func updateSelection(_ range: NSRange, for blockID: UUID) {
    guard selectionByBlockID[blockID] != range else { return }
    selectionByBlockID[blockID] = range
    if range.length == 0 {
        syncTypingMarksFromCursor(for: blockID)
    }
    refreshFormatBar(for: blockID)
}
```

Apply equivalent equality/absence guards to:

- `updateSelectionAnchor(_:for:)`
- `updateRawSelectionAnchor(_:for:)`
- `updateTextFieldFrame(_:for:)`
- `syncTypingMarksFromCursor(for:)`

For `syncTypingMarksFromCursor`, only assign `typingMarks[blockID]` when the calculated set differs.

- [x] **Step 6: Build and run ModelChecks**

Run:

```bash
swift build
swift run NotionDIYModelChecks
```

Expected: both exit 0.

- [x] **Step 7: Reproduce the original project-open scenario**

Package and open the app:

```bash
review_dir="$(mktemp -d /tmp/notiondiy-p0-review.XXXXXX)"
Scripts/package-app.sh --debug --output "$review_dir" --skip-codesign
```

Open the same reference `.notdiy` project used during diagnosis, wait 3 seconds, and inspect process CPU.

Expected:

- workspace becomes interactive within 3 seconds;
- idle CPU falls below 10%;
- typing and selecting text do not restart a sustained CPU loop.

---

### Task 3: Make failed AI payload dumps opt-in

**Files:**
- Modify: `Sources/NotionDIYCore/Domain/AIToolArgumentsJSONRepair.swift`
- Modify: `Tests/NotionDIYModelChecks/AIProviderChecks.swift`

**Interfaces:**
- Produces: `AIToolArgumentsJSONRepair.isFailureDumpEnabled(environment:) -> Bool`

- [x] **Step 1: Add failing environment policy checks**

Add to `runAIProviderChecks()`:

```swift
checkAIToolArgumentsDumpIsOptIn()
```

Add:

```swift
func checkAIToolArgumentsDumpIsOptIn() {
    precondition(!AIToolArgumentsJSONRepair.isFailureDumpEnabled(environment: [:]))
    precondition(!AIToolArgumentsJSONRepair.isFailureDumpEnabled(
        environment: ["NOTIONDIY_DUMP_TOOL_ARGS": "0"]
    ))
    precondition(AIToolArgumentsJSONRepair.isFailureDumpEnabled(
        environment: ["NOTIONDIY_DUMP_TOOL_ARGS": "1"]
    ))
}
```

- [x] **Step 2: Run checks to verify compilation fails**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: compilation fails because `isFailureDumpEnabled` does not exist.

- [x] **Step 3: Implement opt-in policy**

Add:

```swift
public static func isFailureDumpEnabled(
    environment: [String: String] = ProcessInfo.processInfo.environment
) -> Bool {
    environment["NOTIONDIY_DUMP_TOOL_ARGS"] == "1"
}
```

Change `dumpFailedArguments` to:

```swift
guard isFailureDumpEnabled() else { return }
```

Update its comment to say payload dumping is disabled by default.

- [x] **Step 4: Run checks**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`.

---

### Task 4: Report JSON recovery provenance

**Files:**
- Modify: `Sources/NotionDIYCore/Domain/AIToolArgumentsJSONRepair.swift`
- Modify: `Sources/NotionDIYCore/Domain/BlockChangeSetDecoding.swift`
- Modify: `Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift`
- Modify: `Tests/NotionDIYModelChecks/AIProviderChecks.swift`

**Interfaces:**
- Produces:
  - `AIToolArgumentsParseDisposition`
  - `AIToolArgumentsParseResult`
  - `AIToolArgumentsJSONRepair.parse(_:) -> AIToolArgumentsParseResult?`
- Preserves: `AIToolArgumentsJSONRepair.parseObject(_:) -> [String: Any]?`

- [x] **Step 1: Add failing provenance checks**

Add tests for:

```swift
func checkAIToolArgumentsParseReportsStrictInput() {
    let json = #"{"pageID":"00000000-0000-0000-0000-00000000d201","operations":[]}"#
    let result = AIToolArgumentsJSONRepair.parse(json)
    precondition(result?.disposition == .strict)
    precondition(result?.appliedRepairs.isEmpty == true)
}

func checkAIToolArgumentsParseReportsRecovery() {
    let json = #"{"pageID":"00000000-0000-0000-0000-00000000d201","operations":[],}"#
    let result = AIToolArgumentsJSONRepair.parse(json)
    precondition(result?.disposition == .recovered)
    precondition(result?.appliedRepairs.contains(.trailingComma) == true)
}
```

- [x] **Step 2: Run checks to verify compilation fails**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: missing parse result types and `parse(_:)`.

- [x] **Step 3: Add parse result types**

Add:

```swift
public enum AIToolArgumentsRepairKind: String, Equatable, Sendable {
    case extractedJSONObject
    case trailingComma
    case detachedFrameWrapper
    case unclosedArray
    case orphanProperties
    case balancedPrefix
    case truncatedClosure
    case nestedJSONString
}

public enum AIToolArgumentsParseDisposition: String, Equatable, Sendable {
    case strict
    case recovered
}

public struct AIToolArgumentsParseResult: @unchecked Sendable {
    public var object: [String: Any]
    public var disposition: AIToolArgumentsParseDisposition
    public var appliedRepairs: [AIToolArgumentsRepairKind]
}
```

`@unchecked Sendable` is required because Foundation JSON values use `Any`; the result remains local to the decoding call.

- [x] **Step 4: Make repair candidates carry provenance**

Replace the string-only candidate list with a private candidate structure:

```swift
private struct Candidate {
    var json: String
    var repairs: [AIToolArgumentsRepairKind]
}
```

The unchanged sanitized object uses `[]`. Each transformation appends its exact repair kind. Nested JSON strings append `.nestedJSONString`.

Return the first parseable candidate:

```swift
return AIToolArgumentsParseResult(
    object: object,
    disposition: candidate.repairs.isEmpty ? .strict : .recovered,
    appliedRepairs: candidate.repairs
)
```

Keep compatibility:

```swift
public static func parseObject(_ json: String) -> [String: Any]? {
    parse(json)?.object
}
```

- [x] **Step 5: Log recovered design arguments**

In `DesignChangeSetDecoding`, call `parse(_:)`. When disposition is `.recovered`, log the comma-separated repair raw values through `AIExchangeConsoleLog.logToolDecodeFailure` with a `recovered:` prefix. Do not treat recovery as a decode failure and do not dump the payload.

Keep `BlockChangeSetDecoding` behavior compatible by decoding `parse(json)?.object`.

- [x] **Step 6: Run all checks**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: strict and recovered provenance checks pass, existing fixtures still pass.

---

### Task 5: Remove actionable compiler warnings

**Files:**
- Modify: `Sources/NotionDIY/DesignSystem/WorkspaceScrollView.swift`
- Modify: `Sources/NotionDIYCore/Domain/DesignTreeEditing.swift`

**Interfaces:**
- No new public API.

- [x] **Step 1: Isolate AppKit scrollbar configuration**

Annotate the appearance helper:

```swift
@MainActor
enum WorkspaceScrollbarAppearance {
    // existing methods
}
```

Ensure all calls remain on the main actor through SwiftUI/AppKit representables.

- [x] **Step 2: Remove the unused mutation warning**

Change:

```swift
var groupedChildren = selected.map { ... }
```

to:

```swift
let groupedChildren = selected.map { ... }
```

- [x] **Step 3: Build and inspect warnings**

Run:

```bash
swift build 2>&1 | tee /tmp/notiondiy-p0-build.log
```

Expected:

- no `DesignTreeEditing.swift` unused mutation warning;
- no `WorkspaceScrollView.swift` main actor warning;
- Command Line Tools linker search-path warnings may remain because they originate from the installed toolchain rather than repository code.

---

### Task 6: P0 final verification and progress update

**Files:**
- Modify: `docs/2026-07-26-project-progress-and-optimization.md`
- Modify: `docs/superpowers/plans/2026-07-26-p0-stability-hardening.md`

**Interfaces:**
- No code API changes.

- [x] **Step 1: Run full verification**

Run:

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
git diff --check
```

Expected: all commands exit 0, excluding only explicitly documented toolchain warnings.

- [x] **Step 2: Validate desktop and narrow windows**

Check:

- desktop-sized workspace opens and CPU becomes idle;
- narrow workspace opens and editor remains usable;
- type, select, bold/italic/code, mention, undo, and redo;
- AI failed payloads are not written without the opt-in environment variable.

- [x] **Step 3: Update status documents**

In the progress document:

- mark the editor feedback loop as resolved only after CPU verification;
- record JSON provenance and dump policy changes;
- leave P1/P2/P3 pending.

Check completed steps in this plan using `[x]`.

- [x] **Step 4: Review the final diff**

Run:

```bash
git status --short
git diff --stat
git diff --check
```

Confirm no `.notdiy` project, API payload, `.tmp` capture, app bundle, or unrelated user file is included.
