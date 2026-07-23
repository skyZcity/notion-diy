# M0-T 主题与壳层视觉 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 精致系统风 + 克制 Liquid Glass 全面视觉扫一遍（含块编辑器），跟随系统浅色/深色。

**Architecture:** 新增 `WorkspaceChrome` 语义色/间距；参数化 `GlassPanel`；各表面改用 chrome token，不改 M0-S 布局行为。无 schema / 无强制新 ModelCheck。

**Tech Stack:** SwiftUI、AppKit `NSColor` 语义色、现有 DesignSystem

## Global Constraints

- 方向：精致系统风 + 克制 Glass（画板与少量卡片）
- 跟随系统 Appearance；不用自定义调色板 / Appearance 菜单
- 不改拖宽/显隐/独占（M0-S）
- 不改 `renderer.js` 设计稿皮肤；无 schema bump
- 验证：`swift build && swift run NotionDIYModelChecks` + 浅/深色人工目视

## File Structure

| File | Role |
|------|------|
| `Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift` | 语义色与间距 |
| `Sources/NotionDIY/DesignSystem/LiquidGlass.swift` | GlassPanel / IconPill / ChromeCard |
| `ProjectWorkspaceView.swift` | 壳层底色、空状态 |
| `PageTreePane.swift` | 侧栏底 |
| `BlockEditorView.swift` / `BlockEditorRow.swift` | 内容面与行 |
| `DesignPreviewPane.swift` | 画布 + 主 Glass |
| `AIChatPanel.swift` / `ChangeSetCardView.swift` / `DesignChangeSetCardView.swift` | 卡片 |
| `README.md` / `remaining-roadmap.md` | 勾选 M0-T |

---

### Task 1: WorkspaceChrome + GlassPanel 参数化

**Files:**
- Create: `Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift`
- Modify: `Sources/NotionDIY/DesignSystem/LiquidGlass.swift`

**Interfaces:**
- Produces: `WorkspaceChrome` 静态色/间距；`GlassPanel(padding:cornerRadius:)`；`ChromeCard`（小圆角卡片）

- [ ] **Step 1: 新增 `WorkspaceChrome.swift`**

```swift
import AppKit
import SwiftUI

enum WorkspaceChrome {
    static let spacingXS: CGFloat = 8
    static let spacingS: CGFloat = 12
    static let spacingM: CGFloat = 16

    static var windowBackground: Color { Color(nsColor: .windowBackgroundColor) }
    static var sidebarBackground: Color { Color(nsColor: .controlBackgroundColor) }
    static var contentBackground: Color { Color(nsColor: .textBackgroundColor) }
    static var canvasBackground: Color { Color(nsColor: .underPageBackgroundColor) }
    static var separator: Color { Color(nsColor: .separatorColor) }

    static var rowSelected: Color { Color.accentColor.opacity(0.10) }
    static var rowSelectedStroke: Color { Color.accentColor.opacity(0.35) }
    static var secondaryFill: Color { Color.primary.opacity(0.06) }
}
```

- [ ] **Step 2: 参数化 `GlassPanel`，新增 `ChromeCard`**

```swift
struct GlassPanel<Content: View>: View {
    var padding: CGFloat = WorkspaceChrome.spacingM
    var cornerRadius: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(WorkspaceChrome.separator.opacity(0.9), lineWidth: 1)
            }
    }

    @ViewBuilder
    private var panelBackground: some View {
        if #available(macOS 15.0, *) {
            Rectangle().fill(.regularMaterial)
        } else {
            Rectangle().fill(WorkspaceChrome.contentBackground)
        }
    }
}

/// Smaller radius card for AI / ChangeSet / empty-state groups.
struct ChromeCard<Content: View>: View {
    var padding: CGFloat = WorkspaceChrome.spacingS
    @ViewBuilder var content: Content

    var body: some View {
        GlassPanel(padding: padding, cornerRadius: 12, content: { content })
    }
}

struct IconPill: View {
    var systemName: String
    var label: String

    var body: some View {
        Label(label, systemImage: systemName)
            .font(.caption.weight(.medium))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(WorkspaceChrome.secondaryFill, in: Capsule())
    }
}
```

保持现有 `GlassPanel { }` 调用可编译（默认 cornerRadius 18）。

- [ ] **Step 3: 构建**

```bash
swift build
```

Expected: Build complete

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift \
  Sources/NotionDIY/DesignSystem/LiquidGlass.swift
git commit -m "$(cat <<'EOF'
feat: add workspace chrome tokens and parameterized glass panels

EOF
)"
```

---

### Task 2: 壳层、页树、空状态

**Files:**
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`
- Modify: `Sources/NotionDIY/Features/Pages/PageTreePane.swift`

**Interfaces:**
- Consumes: `WorkspaceChrome.*`

- [ ] **Step 1: `OpenedProjectWorkspaceView` 栏底色**

在各栏根上：

```swift
PageTreePane(...)
    .background(WorkspaceChrome.sidebarBackground)

BlockEditorView(...)
    .padding(WorkspaceChrome.spacingS)
    .background(WorkspaceChrome.contentBackground)

DesignPreviewPane(...)
    .padding(WorkspaceChrome.spacingS)
    .background(WorkspaceChrome.canvasBackground)

AIChatPanel(...)
    .background(WorkspaceChrome.sidebarBackground)
```

外层 `.background(WorkspaceChrome.windowBackground)`。

- [ ] **Step 2: 空状态**

`EmptyProjectWorkspaceView`：
- 背景 `WorkspaceChrome.windowBackground`
- 最近项目列表包在 `ChromeCard` 内，去掉 `Color.primary.opacity(0.04)` 大灰块

- [ ] **Step 3: 页树**

保持 `.listStyle(.sidebar)`；若根有额外灰底则改为 `WorkspaceChrome.sidebarBackground` 或透明（让父级侧栏色透出）。

- [ ] **Step 4: 构建**

```bash
swift build
```

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift \
  Sources/NotionDIY/Features/Pages/PageTreePane.swift
git commit -m "$(cat <<'EOF'
feat: apply chrome backgrounds to workspace shell and empty state

EOF
)"
```

---

### Task 3: 块编辑器视觉

**Files:**
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorView.swift`
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorRow.swift`

**Interfaces:**
- Consumes: `WorkspaceChrome.rowSelected` / `rowSelectedStroke` / `secondaryFill` / spacing

- [ ] **Step 1: 编辑器内容面**

`BlockEditorView` 列表区域背景改为 `WorkspaceChrome.contentBackground`（若尚无背景）。

- [ ] **Step 2: 行选中与类型胶囊**

`BlockEditorRow`：

```swift
// type capsule
.background(WorkspaceChrome.secondaryFill, in: Capsule())

// selection
.background(
    RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(isSelected ? WorkspaceChrome.rowSelected : Color.clear)
)
.overlay {
    RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(
            isSelected ? WorkspaceChrome.rowSelectedStroke : Color.clear,
            lineWidth: 1
        )
}
```

`HStack` spacing 用 `WorkspaceChrome.spacingXS` 或保持 10 接近 8pt 网格（可用 8）。

- [ ] **Step 3: 构建**

```bash
swift build
```

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIY/Features/Editor/BlockEditorView.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorRow.swift
git commit -m "$(cat <<'EOF'
feat: polish block editor row selection and type chips

EOF
)"
```

---

### Task 4: 预览画板、卡片、AI

**Files:**
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`
- Modify: `Sources/NotionDIY/Features/AI/ChangeSetCardView.swift`
- Modify: `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift`

**Interfaces:**
- Consumes: `GlassPanel` / `ChromeCard` / `WorkspaceChrome`

- [ ] **Step 1: 预览**

- 外层 VStack 背景已由壳层 `canvasBackground` 提供
- 主画板继续 `GlassPanel { previewContent }`（默认 18 圆角）
- 检查器区块：用 `ChromeCard` 或 `GlassPanel(..., cornerRadius: 12)` 包裹字段组；工具条保持普通控件

- [ ] **Step 2: ChangeSet / DesignChangeSet 卡片**

将 `Color.primary.opacity(0.06)` + stroke 替换为：

```swift
ChromeCard {
    // existing card content without duplicate background
}
```

或等价：`GlassPanel(padding: 12, cornerRadius: 12)`。

- [ ] **Step 3: AI 面板**

消息气泡/列表容器改用 `WorkspaceChrome.secondaryFill` 或 `ChromeCard`；面板根背景已由壳层 sidebar 提供，去掉冲突灰底。

- [ ] **Step 4: 构建与 checks**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: PASS

- [ ] **Step 5: 目视清单（写入报告）**

1. 浅色：侧栏 / 编辑 / 画布分层  
2. 深色：同上可读  
3. 预览画板有 Glass；壳层无满屏材质  
4. 块焦点行与页树选中不刺眼  

- [ ] **Step 6: Commit**

```bash
git add Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift \
  Sources/NotionDIY/Features/Prototype/AIChatPanel.swift \
  Sources/NotionDIY/Features/AI/ChangeSetCardView.swift \
  Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift
git commit -m "$(cat <<'EOF'
feat: apply restrained glass to preview canvas and cards

EOF
)"
```

---

### Task 5: 文档勾选 M0-T

**Files:**
- Modify: `README.md`
- Modify: `docs/superpowers/plans/2026-07-18-remaining-roadmap.md`
- Add/track: spec + plan

- [ ] **Step 1: README**

```markdown
- **M0-T**：主题与壳层视觉（语义色跟随系统；克制 Glass 画板/卡片；块行与空状态打磨）
```

文档区加 design + plan 链接。

- [ ] **Step 2: remaining-roadmap**

```markdown
| M0-T ✅ | 主题与壳层视觉 | WorkspaceChrome；克制 Glass；编辑器/预览/AI/空状态 |
```

- [ ] **Step 3: Commit**

```bash
git add README.md \
  docs/superpowers/plans/2026-07-18-remaining-roadmap.md \
  docs/superpowers/specs/2026-07-23-m0t-theme-chrome-design.md \
  docs/superpowers/plans/2026-07-23-m0t-theme-chrome.md
git commit -m "$(cat <<'EOF'
docs: mark M0-T theme chrome complete

EOF
)"
```

---

## Self-Review

1. **Spec coverage:** tokens ✅；Glass 参数化 ✅；壳层/页树/空状态 ✅；编辑器 ✅；预览/卡片/AI ✅；文档 ✅；非目标明确 ✅  
2. **Placeholder scan:** 无 TBD；IconPill 已写全  
3. **Type consistency:** `WorkspaceChrome` / `GlassPanel` / `ChromeCard` 命名跨任务一致
