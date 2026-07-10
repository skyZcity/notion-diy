---
name: scaffold-macos-notes-app
description: 'Scaffold a native macOS personal notes app inspired by Notion. Use when starting or restructuring this project with Swift, SwiftUI/AppKit, local-first storage, block editing, search, import/export, and Apple Liquid Glass visual language.'
argument-hint: 'optional focus, such as storage, editor, Liquid Glass UI, or tests'
---

# Scaffold macOS Notes App

## Outcome

Create or update the initial project structure for a native macOS personal notes app inspired by Notion, with a usable notes workspace as the first screen, local-first persistence, a separable block/editor domain model, and Liquid Glass-aware macOS UI foundations.

## When to Use

- Starting this repository from an empty or nearly empty workspace.
- Creating the first Swift package, Xcode project, or macOS app skeleton.
- Restructuring early files into the expected boundaries from [AGENTS.md](../../../AGENTS.md).
- Adding foundation layers for notes, blocks, storage, search, editor commands, or Liquid Glass design helpers.

Do not use this skill to add cloud sync, accounts, collaboration, or AI features unless the user explicitly asks for them.

## Procedure

1. Read [AGENTS.md](../../../AGENTS.md) and preserve its product and technical priorities.
2. Inspect the workspace for existing Swift packages, Xcode projects, tests, and docs. If the project already exists, extend the current structure instead of replacing it.
3. Choose the smallest native macOS scaffold that fits the request:
   - Prefer Swift + SwiftUI for the app shell and app entry.
   - Use AppKit only where it materially improves native editor behavior, menu commands, text handling, drag and drop, or window integration.
   - Keep dependencies conservative and justify every new package.
4. Create or align the primary boundaries:
   - `App/` for app entry, scene setup, commands, and window management.
   - `Features/Notes/` for sidebar, note list, editor surface, and block rendering/editing.
   - `Domain/` for workspace, page, note, block, tag, and search models.
   - `Persistence/` for local storage, migrations, import/export, and data compatibility tests.
   - `DesignSystem/` for platform materials, spacing, typography, symbols, and Liquid Glass compatibility helpers.
   - `Tests/` for unit tests around block transforms, persistence, migrations, search, and editor commands.
5. Make the first screen an actual notes workspace, not a landing page. Include a sidebar/workspace frame, note list or outline, and an editor surface with sample local data only when useful for development.
6. For Liquid Glass support, prefer Apple platform-native materials and availability checks. Provide readable fallbacks for older macOS versions; avoid fake glass overlays that reduce contrast or performance.
7. Keep the editor model independent from UI rendering so storage, search, import/export, and future editor surfaces can evolve separately.
8. Add focused tests for any domain behavior introduced during scaffolding, especially block transforms, persistence migrations, and search indexing.
9. Add exact verified build/test commands to the `Validation Commands` section of [AGENTS.md](../../../AGENTS.md) after they work locally.
10. Run the narrowest available validation command. If no executable validation exists yet, validate by reading the generated files and confirming the scaffold is internally consistent.

## Quality Checks

- The app opens directly into a usable notes workspace.
- Local-first behavior is the default; no network, account, sync, collaboration, or AI assumptions are introduced.
- Domain/editor models are not coupled to SwiftUI view layout.
- Liquid Glass usage is platform-aware and readable, with fallbacks.
- Storage changes have a migration path or an explicit placeholder for the first schema.
- [AGENTS.md](../../../AGENTS.md) contains current, verified validation commands once the scaffold can build or test.

## Completion Summary

When finished, report:

- Files or directories created.
- The chosen app/project structure and why it matches the repository instructions.
- Validation commands run and their result.
- Any scaffold gaps intentionally left for the next implementation step.