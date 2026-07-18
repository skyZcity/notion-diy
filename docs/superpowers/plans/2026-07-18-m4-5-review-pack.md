# M4-5 本地评审包 — 实施计划

**Spec:** `docs/superpowers/specs/2026-07-18-m4-5-review-pack-design.md`

### Task 1: Domain + checks
- Add `DesignReviewPackDocument` + `DesignReviewExporter`
- Reuse `DesignHTMLExporter.exportSite` inside `.notdiyreview/`
- `DesignExportChecks`: structure, `review.json` decode, `index.html`
- Commit: `feat(core): export local design review pack`

### Task 2: App UI
- `ProjectFilePanels.pickReviewPackExportLocation`
- Design 工具栏「导出评审包…」
- L10n keys
- Commit: `feat(app): export design review pack from preview pane`

### Task 3: README
- M4-5 delivery status + doc links
- Commit: `docs: note M4-5 local review pack in README`
