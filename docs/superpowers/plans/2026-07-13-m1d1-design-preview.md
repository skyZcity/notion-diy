# M1D-1 Design Preview Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 每页可关联最小 Design JSON（frame/text/rect），持久化到 `designs/`，中央区分栏 WKWebView 只读预览，可一键创建示例画板。

**Architecture:** Core `DesignDocument` + 校验/示例工厂；manifest schema 1→2（`PageRecord.designID`）；Reader/Writer 读写 designs；App `DesignWebView` + 分栏预览；SwiftPM 资源内嵌 HTML/JS 渲染器。

**Tech Stack:** Swift 6、WKWebView、现有 ProjectSession/autosave、`NotionDIYModelChecks`

**Spec:** `docs/superpowers/specs/2026-07-13-m1d1-design-preview-design.md`

---

## Scope

- DesignDocument schema v1；nodes: frame/text/rect；viewport 390
- Manifest v2 + migration；`designs/<id>.json`
- Split pane Notes | Design preview；create sample；read-only WebView
- L10n + README

不做：AI Design ChangeSet、检查器、多设备、导出、回收站级联删 design。

## File Map

- Create: `Sources/NotionDIYCore/Domain/DesignDocument.swift`
- Create: `Tests/NotionDIYModelChecks/DesignChecks.swift`
- Modify: `ProjectModels.swift` — manifest v2, PageRecord.designID
- Modify: `ProjectPackageMigrator.swift` — manifest 1→2
- Modify: Reader/Writer/Validator/Session as needed for designs/
- Create: `Sources/NotionDIY/Resources/DesignRenderer/index.html` (+ app.js if split)
- Modify: `Package.swift` — resources for NotionDIY target
- Create: `Sources/NotionDIY/Features/Design/DesignWebView.swift`
- Modify: `DesignPreviewPane.swift` / workspace layout
- Modify: `ProjectWorkspaceStore.swift` — load/create design
- Modify: `L10n.swift`, `README.md`, `main.swift`

---

### Task 1: DesignDocument + DesignChecks

**Files:** Create `DesignDocument.swift`, `DesignChecks.swift`; modify `main.swift`

- [ ] Model + `DesignDocument.validate` + `DesignDocument.sample(pageID:name:)`
- [ ] Checks: encode/decode, reject unknown type / non-frame root / duplicate ids, sample validates
- [ ] Commit: `feat(core): add DesignDocument model and sample factory`

---

### Task 2: Manifest v2 + designs persistence

**Files:** `ProjectModels.swift`, Migrator, Reader, Writer, Validator, PersistenceChecks

- [ ] `ProjectManifest.currentSchemaVersion = 2`; `PageRecord.designID: UUID? = nil`
- [ ] Migrator: accept manifest 1 and 2; on open if ==1 bump to 2 (pages keep nil designID) — mirror page schema migration pattern (dirty)
- [ ] Load/save `designs/<uuid>.json` into session state (add `designDocuments: [UUID: DesignDocument]` on ProjectState)
- [ ] Checks: v1 manifest opens as v2; design round-trip
- [ ] Commit: `feat(persistence): store designs and migrate manifest to v2`

---

### Task 3: Store create/load + workspace split layout

**Files:** `ProjectWorkspaceStore.swift`, `ProjectWorkspaceView.swift`, L10n

- [ ] `designForSelectedPage()`, `createSampleDesignForSelectedPage()`
- [ ] Layout: Notes | DesignPreview | AI (replace single editor full width)
- [ ] Empty state button creates sample
- [ ] Commit: `feat(workspace): split notes and design preview panes`

---

### Task 4: WKWebView renderer

**Files:** Resources HTML/JS, `DesignWebView.swift`, update `DesignPreviewPane.swift`, Package.swift resources

- [ ] Minimal absolute-position renderer; bridge `setDesign` / `ready` / `error`
- [ ] Inject JSON when design loads; reload on change
- [ ] Commit: `feat(design): render Design JSON in WKWebView`

---

### Task 5: README + final verify

- [ ] README links + M1D-1 bullet
- [ ] `swift build && swift run NotionDIYModelChecks && Scripts/check-app-launch.sh`
- [ ] Commit: `docs: note M1D-1 design preview in README`

---

## Spec Coverage

| Spec | Task |
|------|------|
| Design model + sample | 1 |
| Manifest v2 + designs/ | 2 |
| Split UI + create | 3 |
| WKWebView | 4 |
| README / launch | 5 |

## Notes

- Pin logical width **390**
- Unknown node type → validation failure
- Trash page: keep design files this round
- Add `.copy` resources in Package.swift for DesignRenderer

---
