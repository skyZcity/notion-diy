# M2-3 Click Links Implementation Plan

> **For agentic workers:** Use subagent-driven-development or implement end-to-end.

**Goal:** DesignNode optional `linkURL`; preview opens via App bridge; export uses window.open.

**Spec:** `docs/superpowers/specs/2026-07-17-m2-3-click-links-design.md`

## Global Constraints

- Schema 1→2; accept 1 and 2 on read; migrate to 2 when dirty/save
- `linkURL` optional; invalid URLs ignored for click
- Preview: bridge `openURL` → NSWorkspace; Export: window.open
- `swift build` + `NotionDIYModelChecks`

---

### Task 1: Model schema v2 + checks

- Add `linkURL: String?` to DesignNode
- `currentSchemaVersion = 2`
- `validate` accepts schemaVersion 1 or 2 (or migrate to 2 before validate)
- Reader: if design schemaVersion == 1, set to 2 and mark design dirty if session supports it
- Sample button rect gets `linkURL: "https://example.com"`
- `DesignNode.effectiveLinkURL` helper: trim; allow http/https/# only
- Checks: v1 decode; link round-trip; effectiveLinkURL rejects `javascript:`

Commit: `feat(core): add DesignNode linkURL and schema v2`

### Task 2: Renderer + WebView bridge

- renderer.js: attach click when effective link present
- post openURL in WK; else window.open
- DesignWebView Coordinator handle `openURL` → NSWorkspace.shared.open
- DesignHTMLExporter already copies renderer.js — no HTML change required beyond JSON containing linkURL

Commit: `feat(design): open DesignNode linkURL from preview and export`

### Task 3: README

- Note M2-3 click links
- Commit: `docs: note M2-3 design click links in README`
