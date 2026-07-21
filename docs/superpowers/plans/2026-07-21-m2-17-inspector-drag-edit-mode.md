# M2-17 检查器字段补齐 + 编辑/播放 + 拖拽改位 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 工作区设计预览支持编辑/播放切换；编辑态扩展检查器字段并拖拽改 `x`/`y`；不 bump Design schema。

**Architecture:** 在 `renderer.js` 维护 `interactionMode`；编辑态 pointer 拖动改 DOM，mouseup 经 `moveNode` bridge 写回；Swift 侧 `PreviewDeviceState` + `DesignWebView` 推送模式并扩展检查器；复用 `updateDesignNode`。

**Tech Stack:** SwiftUI / AppKit、WKWebView、`NotionDIYCore` Design 模型、`NotionDIYModelChecks`

## Global Constraints

- Design schema **不 bump**（当前仍为既有 version；仅编辑已有字段）
- 不持久化 `interactionMode`（默认 `.edit`；换页可保留模式，重开应用重置）
- 导出 HTML / 评审包行为不变（等价播放态；不调用 `setInteractionMode`）
- 禁止拖 root frame；死区：设计坐标位移小于 2 不发 `moveNode`
- 验证：`swift build && swift run NotionDIYModelChecks`

## File Structure

| File | Role |
|------|------|
| `Sources/NotionDIYCore/Domain/DesignPreviewInteractionMode.swift` | `edit` / `play` 枚举（Core，供 UI 与 checks） |
| `Sources/NotionDIY/Resources/DesignRenderer/renderer.js` | 模式、拖拽、`moveNode`、点击分支 |
| `Sources/NotionDIY/Features/Design/DesignWebView.swift` | bridge：`onMoveNode`、`interactionMode` → JS |
| `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift` | 工具栏分段、检查器字段、写回 |
| `Sources/NotionDIY/Localization/L10n.swift` | `design.mode.edit` / `play`；更新 subtitle |
| `Tests/NotionDIYModelChecks/DesignChecks.swift` | bridge / 字段写回 checks |
| `README.md`、`docs/superpowers/plans/2026-07-18-remaining-roadmap.md` | 交付勾选 |

---

### Task 1: InteractionMode 枚举 + 失败 checks

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignPreviewInteractionMode.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignChecks.swift`
- Modify: `Package.swift` only if new file is not auto-picked by SwiftPM recursive sources (usually auto)

**Interfaces:**
- Produces: `public enum DesignPreviewInteractionMode: String, CaseIterable, Equatable, Sendable { case edit, play }`

- [ ] **Step 1: 扩展 checks（先让新断言失败）**

在 `checkDesignInspectorRendererBridge` 末尾追加（保留原有断言）：

```swift
try check(rendererJS.contains("setInteractionMode"), "renderer should expose setInteractionMode")
try check(rendererJS.contains("moveNode"), "renderer should post moveNode")
try check(rendererJS.contains("interactionMode"), "renderer should track interactionMode")
```

在 `runDesignChecks` 中于 `checkDesignInspectorRendererBridge()` 之后调用：

```swift
try checkDesignInspectorExtendedFieldsReplace()
```

新增：

```swift
func checkDesignInspectorExtendedFieldsReplace() throws {
    var document = validDesignDocument()
    let buttonID = buttonNodeID
    let titleID = titleNodeID

    let okButton = DesignDocument.replaceNode(id: buttonID, in: &document.root) { node in
        node.cornerRadius = 12
        node.hoverFill = "$accent"
        node.pressFill = "#1D4ED8"
        node.transitionMs = 200
        node.linkURL = "https://example.com"
        node.linkPageID = designPageID
        node.x = 40
        node.y = 220
    }
    try check(okButton, "replaceNode should update button style/link/position")
    let button = document.node(id: buttonID)
    try check(button?.cornerRadius == 12, "cornerRadius should write back")
    try check(button?.hoverFill == "$accent", "hoverFill should write back")
    try check(button?.pressFill == "#1D4ED8", "pressFill should write back")
    try check(button?.transitionMs == 200, "transitionMs should write back")
    try check(button?.linkURL == "https://example.com", "linkURL should write back")
    try check(button?.linkPageID == designPageID, "linkPageID should write back")
    try check(button?.x == 40 && button?.y == 220, "move should write x/y")

    let okTitle = DesignDocument.replaceNode(id: titleID, in: &document.root) { node in
        node.fontSize = 32
    }
    try check(okTitle, "replaceNode should update fontSize")
    try check(document.node(id: titleID)?.fontSize == 32, "fontSize should write back")

    try check(
        DesignPreviewInteractionMode.allCases.map(\.rawValue) == ["edit", "play"],
        "interaction modes should be edit and play"
    )
}
```

- [ ] **Step 2: 跑 checks，确认新 renderer 断言失败**

```bash
swift run NotionDIYModelChecks
```

Expected: FAIL — missing `setInteractionMode` / `moveNode` / `interactionMode` in renderer.js

- [ ] **Step 3: 添加枚举**

```swift
import Foundation

public enum DesignPreviewInteractionMode: String, CaseIterable, Equatable, Sendable {
    case edit
    case play
}
```

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIYCore/Domain/DesignPreviewInteractionMode.swift \
  Tests/NotionDIYModelChecks/DesignChecks.swift
git commit -m "$(cat <<'EOF'
test: add M2-17 interaction mode and inspector field checks

EOF
)"
```

---

### Task 2: renderer.js — 模式、点击分支、拖拽、`moveNode`

**Files:**
- Modify: `Sources/NotionDIY/Resources/DesignRenderer/renderer.js`

**Interfaces:**
- Consumes: existing `post`, `setSelectedNode`, `applyFit` scale
- Produces: `window.__notiondiy.setInteractionMode(mode)`；bridge `moveNode { nodeID, x, y }`

- [ ] **Step 1: 在 IIFE 顶部状态区增加**

```javascript
  let interactionMode = "edit"; // "edit" | "play"
  let currentFitScale = 1;
  let dragState = null; // { nodeID, el, startX, startY, origLeft, origTop, moved }
```

- [ ] **Step 2: 在 `applyFit` 内保存 scale**

将计算得到的 `scale` 赋给 `currentFitScale`（在 `viewport.style.transform = ...` 之前）：

```javascript
    currentFitScale = scale;
```

- [ ] **Step 3: 实现 `setInteractionMode`**

```javascript
  function setInteractionMode(mode) {
    interactionMode = mode === "play" ? "play" : "edit";
    dragState = null;
    if (currentDesign && currentDesign.root) {
      renderDesign(currentDesign);
    }
  }
```

（重渲染以刷新 cursor / 监听分支；可接受。）

- [ ] **Step 4: 改写 `renderNode` 内点击与拖拽**

替换现有 `el.addEventListener("click", ...)` 块为：

1. 若节点有链接且 `interactionMode === "play"`：`cursor = pointer`（与现网一致）
2. 若 `interactionMode === "edit"` 且节点不是 root（`node.id !== currentDesign.root.id`）：`cursor = grab`
3. `click`：
   - **play**：保留现有逻辑（有链接且非 `altKey` → `openPage`/`openURL`；否则 `selectNode`）
   - **edit**：始终 `preventDefault` + `stopPropagation` + `post("selectNode", { nodeID: node.id })`（不打开链接）
4. **edit 且非 root**：在 `el` 上：
   - `pointerdown`：若 `String(node.id) === selectedNodeID`，则
     ```javascript
     dragState = {
       nodeID: String(node.id),
       el: el,
       startX: event.clientX,
       startY: event.clientY,
       origLeft: Number(node.x) || 0,
       origTop: Number(node.y) || 0,
       moved: false
     };
     el.setPointerCapture(event.pointerId);
     event.preventDefault();
     event.stopPropagation();
     ```
     否则不设 `dragState`（让 click 去选中）
   - 在 `viewport`（或 `document`）级只注册一次 `pointermove` / `pointerup` / `pointercancel`（在 IIFE 初始化时，勿在每个 `renderNode` 重复绑）：

```javascript
  function onPointerMove(event) {
    if (!dragState) return;
    var scale = currentFitScale || 1;
    var dx = (event.clientX - dragState.startX) / scale;
    var dy = (event.clientY - dragState.startY) / scale;
    if (Math.abs(dx) >= 2 || Math.abs(dy) >= 2) {
      dragState.moved = true;
    }
    var x = dragState.origLeft + dx;
    var y = dragState.origTop + dy;
    dragState.el.style.left = x + "px";
    dragState.el.style.top = y + "px";
    dragState.el.style.cursor = "grabbing";
  }

  function onPointerUp(event) {
    if (!dragState) return;
    var state = dragState;
    dragState = null;
    state.el.style.cursor = "grab";
    if (!state.moved) return;
    var scale = currentFitScale || 1;
    var x = state.origLeft + (event.clientX - state.startX) / scale;
    var y = state.origTop + (event.clientY - state.startY) / scale;
    post("moveNode", { nodeID: state.nodeID, x: x, y: y });
  }
```

在 IIFE 末尾 `ready` 之前：

```javascript
  document.addEventListener("pointermove", onPointerMove);
  document.addEventListener("pointerup", onPointerUp);
  document.addEventListener("pointercancel", onPointerUp);
```

5. 若 `dragState.moved`，在对应节点的 `click` 里 `stopPropagation` 并 return，避免拖完又触发选中抖动（可用节点上 `click` 检查：若刚结束的拖带 `moved`，跳过——最简单：`pointerup` 后若 `moved`，在短时间设 `suppressClick = true`）：

```javascript
  let suppressClick = false;
  // in onPointerUp when state.moved:
  suppressClick = true;
  setTimeout(function () { suppressClick = false; }, 0);
  // in click handlers:
  if (suppressClick) {
    event.preventDefault();
    event.stopPropagation();
    return;
  }
```

- [ ] **Step 5: 导出 API**

```javascript
  window.__notiondiy = {
    setDesign: setDesign,
    setViewport: setViewport,
    setSelectedNode: setSelectedNode,
    setInteractionMode: setInteractionMode
  };
  window.setInteractionMode = setInteractionMode;
```

- [ ] **Step 6: 跑 checks**

```bash
swift run NotionDIYModelChecks
```

Expected: PASS（含 Task 1 新增断言）

- [ ] **Step 7: Commit**

```bash
git add Sources/NotionDIY/Resources/DesignRenderer/renderer.js
git commit -m "$(cat <<'EOF'
feat: add design edit/play mode and drag move in renderer

EOF
)"
```

---

### Task 3: DesignWebView bridge

**Files:**
- Modify: `Sources/NotionDIY/Features/Design/DesignWebView.swift`

**Interfaces:**
- Consumes: `DesignPreviewInteractionMode`
- Produces: `var interactionMode: DesignPreviewInteractionMode = .edit`；`var onMoveNode: ((UUID, Double, Double) -> Void)?`

- [ ] **Step 1: 扩展 `DesignWebView` 属性**

```swift
    var interactionMode: DesignPreviewInteractionMode = .edit
    var onMoveNode: ((UUID, Double, Double) -> Void)? = nil
```

- [ ] **Step 2: Coordinator 增加**

```swift
        var interactionMode: DesignPreviewInteractionMode = .edit
        var onMoveNode: ((UUID, Double, Double) -> Void)?
```

`makeCoordinator` / `updateNSView` / `init` 传入并更新 `onMoveNode`、`interactionMode`。

- [ ] **Step 3: 处理 `moveNode`**

在 `userContentController` switch 增加：

```swift
            case "moveNode":
                if let nodeIDString = body["nodeID"] as? String,
                   let nodeID = UUID(uuidString: nodeIDString)
                {
                    let x = (body["x"] as? NSNumber)?.doubleValue
                        ?? (body["x"] as? Double)
                        ?? 0
                    let y = (body["y"] as? NSNumber)?.doubleValue
                        ?? (body["y"] as? Double)
                        ?? 0
                    onMoveNode?(nodeID, x, y)
                }
```

- [ ] **Step 4: `pushInteractionModeIfReady`**

```swift
        func pushInteractionModeIfReady() {
            guard isReady, let webView else { return }
            let mode = interactionMode.rawValue
            let script = "window.__notiondiy.setInteractionMode(\"\(mode)\");"
            webView.evaluateJavaScript(script) { _, error in
                if let error {
                    Task { @MainActor in
                        self.onRendererError?(error.localizedDescription)
                    }
                }
            }
        }
```

在 `pushDesignIfReady` 成功回调里，于 `pushSelectedNodeIfReady()` 之后调用 `pushInteractionModeIfReady()`。  
在 `updateNSView` 末尾调用 `pushInteractionModeIfReady()`（与 selected 推送并列）。

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIY/Features/Design/DesignWebView.swift
git commit -m "$(cat <<'EOF'
feat: bridge design moveNode and interactionMode

EOF
)"
```

---

### Task 4: DesignPreviewPane — 模式切换 + 拖拽写回 + 检查器字段

**Files:**
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

**Interfaces:**
- Consumes: `DesignWebView.onMoveNode`、`interactionMode`；`store.updateDesignNode`
- Produces: 工具栏编辑/播放；扩展 inspector 草稿字段

- [ ] **Step 1: L10n**

英文 `en`：

```swift
        "design.subtitle": "Design canvas preview",
        "design.mode.edit": "Edit",
        "design.mode.play": "Play",
```

中文 `zhHans`：

```swift
        "design.subtitle": "设计画板预览",
        "design.mode.edit": "编辑",
        "design.mode.play": "播放",
```

- [ ] **Step 2: `PreviewDeviceState` 增加字段**

```swift
    @Published var interactionMode: DesignPreviewInteractionMode = .edit
    @Published var inspectorFontSize = ""
    @Published var inspectorCornerRadius = ""
    @Published var inspectorHoverFill = ""
    @Published var inspectorPressFill = ""
    @Published var inspectorTransitionMs = ""
    @Published var inspectorLinkURL = ""
    @Published var inspectorLinkPageID = ""
```

- [ ] **Step 3: 工具栏分段**

在设备 `Picker` 之后（`showsDevicePicker` 为真时）增加：

```swift
            if showsDevicePicker {
                Picker("", selection: $previewDeviceState.interactionMode) {
                    Text(L10n.tr("design.mode.edit")).tag(DesignPreviewInteractionMode.edit)
                    Text(L10n.tr("design.mode.play")).tag(DesignPreviewInteractionMode.play)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
            }
```

- [ ] **Step 4: `designWebView` 接线**

```swift
        DesignWebView(
            design: design,
            library: store.projectComponentLibrary,
            device: previewDevice,
            selectedNodeID: previewDeviceState.selectedDesignNodeID,
            interactionMode: previewDeviceState.interactionMode,
            onOpenPage: { store.selectPage($0) },
            onSelectNode: { selectDesignNode($0) },
            onMoveNode: { nodeID, x, y in
                handleMoveNode(id: nodeID, x: x, y: y)
            }
        )
```

```swift
    private func handleMoveNode(id: UUID, x: Double, y: Double) {
        store.updateDesignNode(id: id) { node in
            node.x = x
            node.y = y
        }
        if previewDeviceState.selectedDesignNodeID == id {
            previewDeviceState.isInspectorSyncing = true
            previewDeviceState.inspectorX = formattedInspectorNumber(x)
            previewDeviceState.inspectorY = formattedInspectorNumber(y)
            previewDeviceState.isInspectorSyncing = false
        }
    }
```

- [ ] **Step 5: 扩展 `clearDesignNodeSelection` / `syncInspectorFields`**

清空与同步新增的 7 个 inspector 字符串（hover/press/transition/fontSize/cornerRadius/linkURL/linkPageID）。  
`linkPageID` 显示为 `node.linkPageID?.uuidString ?? ""`。

- [ ] **Step 6: 检查器 UI**

在现有 stroke 字段后、`清除选中` 前插入：

- `type == .text`：`fontSize` number field → `commitInspectorTypography()`
- `type == .rect`：`cornerRadius` number field → `commitInspectorCornerRadius()`
- 始终（可编辑当 `interactionMode == .edit`）：`hoverFill`、`pressFill`、`transitionMs`、`linkURL`、`linkPageID` 文本/数字

播放态：所有 `TextField` / number field 加 `.disabled(previewDeviceState.interactionMode == .play)`。

写回辅助：

```swift
    private func commitInspectorTypography() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let raw = previewDeviceState.inspectorFontSize.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID) { node in
            if raw.isEmpty {
                node.fontSize = nil
            } else if let value = Double(raw), value > 0 {
                node.fontSize = value
            }
        }
    }

    private func commitInspectorCornerRadius() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let raw = previewDeviceState.inspectorCornerRadius.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID) { node in
            if raw.isEmpty {
                node.cornerRadius = nil
            } else if let value = Double(raw), value >= 0 {
                node.cornerRadius = value
            }
        }
    }

    private func commitInspectorInteraction() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let hover = previewDeviceState.inspectorHoverFill.trimmingCharacters(in: .whitespacesAndNewlines)
        let press = previewDeviceState.inspectorPressFill.trimmingCharacters(in: .whitespacesAndNewlines)
        let transitionRaw = previewDeviceState.inspectorTransitionMs.trimmingCharacters(in: .whitespacesAndNewlines)
        let linkURL = previewDeviceState.inspectorLinkURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let linkPageRaw = previewDeviceState.inspectorLinkPageID.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID) { node in
            node.hoverFill = hover.isEmpty ? nil : hover
            node.pressFill = press.isEmpty ? nil : press
            if transitionRaw.isEmpty {
                node.transitionMs = nil
            } else if let ms = Double(transitionRaw), ms >= 0 {
                node.transitionMs = ms
            }
            node.linkURL = linkURL.isEmpty ? nil : linkURL
            if linkPageRaw.isEmpty {
                node.linkPageID = nil
            } else if let id = UUID(uuidString: linkPageRaw) {
                node.linkPageID = id
            }
        }
    }
```

几何/fill/style 的既有 commit 函数开头同样 `guard interactionMode == .edit`。

- [ ] **Step 7: 构建与 checks**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: PASS

- [ ] **Step 8: Commit**

```bash
git add Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift \
  Sources/NotionDIY/Localization/L10n.swift
git commit -m "$(cat <<'EOF'
feat: wire edit/play mode, drag writeback, and extended inspector

EOF
)"
```

---

### Task 5: 文档

**Files:**
- Modify: `README.md`
- Modify: `docs/superpowers/plans/2026-07-18-remaining-roadmap.md`
- Modify: `README.md` 文档列表（增加 M2-17 spec/plan 链接，若该节有逐项链接）

- [ ] **Step 1: README「当前交付状态」增加**

```markdown
- **M2-17**：编辑/播放模式；检查器补齐 fontSize/cornerRadius/交互态/链接；编辑态拖拽改位
```

并在文档列表加入：

```markdown
- [M2-17 检查器与拖拽编辑设计](docs/superpowers/specs/2026-07-21-m2-17-inspector-drag-edit-mode-design.md)
- [M2-17 实施计划](docs/superpowers/plans/2026-07-21-m2-17-inspector-drag-edit-mode.md)
```

- [ ] **Step 2: remaining-roadmap 表增加一行**

```markdown
| M2-17 ✅ | 编辑/播放 + 检查器字段 + 拖拽改位 | 默认编辑；播放恢复链接；mouseup 写回 x/y；无 schema bump |
```

- [ ] **Step 3: Commit**

```bash
git add README.md docs/superpowers/plans/2026-07-18-remaining-roadmap.md \
  docs/superpowers/specs/2026-07-21-m2-17-inspector-drag-edit-mode-design.md \
  docs/superpowers/plans/2026-07-21-m2-17-inspector-drag-edit-mode.md
git commit -m "$(cat <<'EOF'
docs: mark M2-17 inspector drag edit mode complete

EOF
)"
```

（若执行时 spec/plan 尚未入库，本步一并加入。）

---

## Spec coverage (self-review)

| Spec 要求 | Task |
|-----------|------|
| 编辑/播放切换，默认 edit | 2, 4 |
| 检查器新字段 + 按类型显示 | 1, 4 |
| 编辑态拖拽改位、禁 root、死区 | 2, 4 |
| 播放态链接 / Option+选中 | 2 |
| `moveNode` / `setInteractionMode` bridge | 2, 3 |
| 不 bump schema；导出不变 | Global + 各 task |
| ModelChecks + README | 1, 5 |

无 TBD；类型名 `DesignPreviewInteractionMode` 在 Task 1–4 一致。
