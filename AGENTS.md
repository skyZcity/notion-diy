# AGENTS.md

## Project Direction

This repository is intended for an AI-driven macOS design prototyping tool. Treat the product as a native, local-first productivity app: a left-side AI design conversation, a right-side Liquid Glass prototype preview, and a generated file tree are the core first-screen workflow.

## Product Priorities

- Build the first screen as the usable prototype workspace, not a marketing or landing page.
- Prefer native macOS interactions: keyboard-first navigation, command menus, sidebar/workspace structure, drag and drop, contextual menus, and system accessibility.
- Support Apple's current Liquid Glass visual language where available, while keeping fallbacks polished on older macOS versions.
- Keep prototype data portable. Prefer transparent local persistence and explicit import/export paths over opaque storage.
- Do not add cloud sync, accounts, collaboration, or external AI service integrations unless the user explicitly asks for them.

## Technical Direction

- Prefer Swift + SwiftUI/AppKit for the macOS app unless the user chooses another stack.
- If using SwiftUI, use system materials and platform-native controls before custom glass effects. Avoid fake glass layers that hurt readability or performance.
- Isolate prototype, chat, and file-tree models from UI rendering so storage, search, generation, and import/export can evolve without rewriting the workspace shell.
- Keep dependencies conservative. Add libraries only when they solve a concrete editor, persistence, search, or macOS integration problem.

## Expected Architecture

- `Sources/NotionDIY/App/`: app entry, scene setup, commands, window management.
- `Sources/NotionDIY/Features/Prototype/`: AI chat rail, design preview canvas, and generated file tree.
- `Sources/NotionDIY/DesignSystem/`: shared materials, spacing, typography, icons, and Liquid Glass compatibility helpers.
- `Sources/NotionDIYCore/Domain/`: prototype workspace, chat message, file tree, and design element models.
- `Tests/NotionDIYModelChecks/`: executable model checks that avoid unavailable XCTest/Swift Testing runtime dependencies in the current Command Line Tools setup.
- Future `Persistence/`: local storage, migrations, import/export.

## Development Practices

- Before editing, identify the owning feature or model and make the smallest change that exercises the intended behavior.
- Add or update focused checks for prototype models, persistence migrations, search indexing, generation, and keyboard/editor behavior when those areas change.
- Preserve user data compatibility. Any storage schema change needs an explicit migration path and a test.
- Avoid broad visual rewrites when implementing behavior. Keep design changes scoped to the requested surface.
- Validate UI work on at least one desktop-sized macOS window and one narrow window size.

## Validation Commands

- Build the macOS SwiftUI app and model-check target: `swift build`
- Run local model checks: `swift run NotionDIYModelChecks`
- `swift test` is not currently reliable in this Command Line Tools environment because XCTest and Swift Testing runtime dependencies are unavailable.

## Cursor Cloud specific instructions

Cloud Agent VMs for this multi-repo environment are Linux. This app targets macOS 15 and links SwiftUI plus AppKit (`NotionDIY` and `NotionDIYEditor`). `swift build`, `swift run NotionDIY`, and `swift run NotionDIYModelChecks` cannot run on that Linux image. Use a Mac with a matching Xcode toolchain for those commands. The Linux environment starts the sibling Python app in `crossborder` instead.