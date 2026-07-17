# M2-5 Multipage HTML Export Plan

**Spec:** `docs/superpowers/specs/2026-07-17-m2-5-multipage-export-design.md`

### Task 1: Exporter + renderer + checks
- Add `DesignHTMLExportPage` + `exportSite(startPageID:pages:device:toDirectory:rendererJavaScript:)`
- Keep or thin-wrap old `export(...)` as single-page `exportSite`
- Each HTML embeds design + setViewport + `window.__notiondiyPageFiles = {...}`
- renderer.js: export path for linkPageID uses pageFiles map
- DesignExportChecks: multipage + single page
- Commit: `feat(core): export multipage Design HTML sites`

### Task 2: App BFS + pane
- Helper to collect reachable designs from store state
- DesignPreviewPane calls exportSite
- Commit: `feat(app): export reachable Design pages as HTML site`

### Task 3: README
- M2-5 notes + delivery status
- Commit: `docs: note M2-5 multipage HTML export in README`
