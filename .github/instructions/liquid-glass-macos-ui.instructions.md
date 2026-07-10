---
description: "Use when building or reviewing macOS SwiftUI/AppKit UI with Apple Liquid Glass, native materials, visual effects, accessibility, window chrome, sidebars, editors, or design-system components."
name: "Liquid Glass macOS UI"
applyTo: ["**/*.swift", "DesignSystem/**", "Features/**"]
---

# Liquid Glass macOS UI

- Treat Liquid Glass as a native macOS visual language, not a decorative overlay. Prefer SwiftUI/AppKit system materials, `VisualEffectView`/`NSVisualEffectView` bridges when needed, platform controls, and semantic colors before custom blur or translucency.
- Use availability checks for APIs that require newer macOS releases. Provide readable fallbacks on older macOS versions instead of hiding controls or degrading contrast.
- Keep the notes workspace usable first: sidebar, note list, command surfaces, and editor text must remain legible over materials in light mode, dark mode, active windows, inactive windows, and high-contrast accessibility settings.
- Do not stack translucent panels inside translucent panels. Use glass/material effects for app chrome, sidebar backgrounds, toolbar regions, popovers, and focused command surfaces; keep dense editor content on stable readable backgrounds.
- Avoid fake glass made from arbitrary gradients, opacity layers, heavy shadows, or large blur stacks. If a custom compatibility helper is needed, place it under `DesignSystem/` and keep the public API small.
- Use SF Symbols and platform-native controls for toolbar, sidebar, inspector, and command actions. Do not replace standard macOS affordances with web-style decorative cards.
- Respect macOS interaction norms: keyboard navigation, focus rings, context menus, drag and drop, resizable windows, menu commands, accessibility labels, and reduced transparency/motion preferences.
- Validate UI changes at a desktop-sized window and a narrow window. Check that text does not overlap, controls remain reachable, and material backgrounds preserve contrast.

Example pattern:

```swift
if #available(macOS 15.0, *) {
    content
        .background(.regularMaterial)
} else {
    content
        .background(Color(nsColor: .windowBackgroundColor))
}
```