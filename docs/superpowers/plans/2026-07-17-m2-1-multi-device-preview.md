# M2-1 Multi-Device Preview Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Design 只读预览上用 Phone / Tablet / Desktop 分段切换同一份 Design JSON，内容在设备逻辑视口内 Fit 缩放，外层为简易标注框。

**Architecture:** Core `DesignPreviewDevice` 提供三档尺寸与 Fit scale 纯函数；JS renderer 增加 `setViewport`；`DesignWebView` 传入 `device`；`DesignPreviewPane` 分段控件 + 设备框，pending 并排两侧共用同一 device。无 schema 变更。

**Tech Stack:** Swift 6、SwiftUI、WKWebView、现有 DesignRenderer、`NotionDIYModelChecks`

**Spec:** `docs/superpowers/specs/2026-07-17-m2-1-multi-device-preview-design.md`

## Global Constraints

- 视口写死：Phone `390×844`、Tablet `768×1024`、Desktop `1280×800`
- 默认设备：Phone；选中设备仅内存，不持久化
- 渲染：contain Fit（`scale = min(vw/cw, vh/ch)`），居中；无真响应式重排
- 外观：简易圆角标注框 + `设备名 · 宽×高`；无拟物皮肤
- 无 `.notdiy` schema / manifest 版本变更
- Pending 并排两侧共用同一 `previewDevice`
- 验证：`swift build`、`swift run NotionDIYModelChecks`（不用 `swift test`）
- 中英文 L10n

---

## Scope

- `DesignPreviewDevice` + Fit scale helper + ModelChecks
- JS `setViewport` + Fit
- `DesignWebView(device:)`
- `DesignPreviewPane` 分段 + 设备框；pending 同步
- README

不做：多 Screen、导出、三板并排、设备皮肤、持久化设备选择。

## File Map

- Create: `Sources/NotionDIYCore/Domain/DesignPreviewDevice.swift`
- Create or Modify: `Tests/NotionDIYModelChecks/DesignChecks.swift`（或新建 `DesignPreviewDeviceChecks.swift`）
- Modify: `Tests/NotionDIYModelChecks/main.swift`（若新建 checks 文件）
- Modify: `Sources/NotionDIY/Resources/DesignRenderer/renderer.js`
- Modify: `Sources/NotionDIY/Resources/DesignRenderer/index.html`（若需 viewport 外壳节点）
- Modify: `Sources/NotionDIY/Features/Design/DesignWebView.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`
- Modify: `README.md`

---

### Task 1: DesignPreviewDevice + Fit scale + ModelChecks

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignPreviewDevice.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignChecks.swift`（追加检查；若文件过长可 Create `DesignPreviewDeviceChecks.swift` 并改 `main.swift`）

**Interfaces:**
- Produces:
  - `DesignPreviewDevice` (`phone` | `tablet` | `desktop`) with `size: CGSize`
  - `DesignPreviewFit.scale(contentWidth:contentHeight:viewportWidth:viewportHeight:) -> Double`

- [ ] **Step 1: 写失败检查**

```swift
func checkDesignPreviewDeviceSizes() {
    precondition(DesignPreviewDevice.phone.size == CGSize(width: 390, height: 844))
    precondition(DesignPreviewDevice.tablet.size == CGSize(width: 768, height: 1024))
    precondition(DesignPreviewDevice.desktop.size == CGSize(width: 1280, height: 800))
    precondition(DesignPreviewDevice.allCases.count == 3)
}

func checkDesignPreviewFitScaleContain() {
    // content 390x844 into 390x844 → 1
    precondition(DesignPreviewFit.scale(
        contentWidth: 390, contentHeight: 844,
        viewportWidth: 390, viewportHeight: 844
    ) == 1)

    // content 390x844 into 195x422 → 0.5
    precondition(DesignPreviewFit.scale(
        contentWidth: 390, contentHeight: 844,
        viewportWidth: 195, viewportHeight: 422
    ) == 0.5)

    // zero content → 1 (safe default)
    precondition(DesignPreviewFit.scale(
        contentWidth: 0, contentHeight: 100,
        viewportWidth: 390, viewportHeight: 844
    ) == 1)
}
```

在 `runDesignChecks()`（或新 `runDesignPreviewDeviceChecks()`）中调用上述函数。

- [ ] **Step 2:** `swift run NotionDIYModelChecks` — 期望失败（类型未定义）

- [ ] **Step 3: 实现**

```swift
import CoreGraphics
import Foundation

public enum DesignPreviewDevice: String, CaseIterable, Equatable, Sendable {
    case phone
    case tablet
    case desktop

    public var size: CGSize {
        switch self {
        case .phone: return CGSize(width: 390, height: 844)
        case .tablet: return CGSize(width: 768, height: 1024)
        case .desktop: return CGSize(width: 1280, height: 800)
        }
    }
}

public enum DesignPreviewFit {
    public static func scale(
        contentWidth: Double,
        contentHeight: Double,
        viewportWidth: Double,
        viewportHeight: Double
    ) -> Double {
        guard contentWidth > 0, contentHeight > 0,
              viewportWidth > 0, viewportHeight > 0
        else {
            return 1
        }
        return min(viewportWidth / contentWidth, viewportHeight / contentHeight)
    }
}
```

- [ ] **Step 4:** `swift build && swift run NotionDIYModelChecks` — 通过

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIYCore/Domain/DesignPreviewDevice.swift \
  Tests/NotionDIYModelChecks/DesignChecks.swift \
  Tests/NotionDIYModelChecks/main.swift
git commit -m "$(cat <<'EOF'
feat(core): add DesignPreviewDevice presets and fit scale

EOF
)"
```

---

### Task 2: JS setViewport + Fit

**Files:**
- Modify: `Sources/NotionDIY/Resources/DesignRenderer/index.html`
- Modify: `Sources/NotionDIY/Resources/DesignRenderer/renderer.js`

**Interfaces:**
- Consumes: none from Task 1 (JS mirrors Fit math)
- Produces: `window.__notiondiy.setDesign`、`window.__notiondiy.setViewport({ width, height })`

- [ ] **Step 1: HTML 外壳**

确保存在可缩放的内容层，例如：

```html
<div id="stage">
  <div id="viewport"></div>
</div>
```

`#stage` 为逻辑视口（overflow hidden，相对定位）；`#viewport` 为内容根（transform-origin center，将用 scale）。

- [ ] **Step 2: renderer.js**

替换硬编码 `viewport.style.width = "390px"` 逻辑为：

```javascript
let currentDesign = null;
let viewportSize = { width: 390, height: 844 };

function applyFit() {
  if (!currentDesign || !currentDesign.root) return;
  const root = currentDesign.root;
  const contentW = Number(root.width) || 0;
  const contentH = Number(root.height) || 0;
  const vw = viewportSize.width;
  const vh = viewportSize.height;

  stage.style.width = vw + "px";
  stage.style.height = vh + "px";
  stage.style.position = "relative";
  stage.style.overflow = "hidden";

  let scale = 1;
  if (contentW > 0 && contentH > 0 && vw > 0 && vh > 0) {
    scale = Math.min(vw / contentW, vh / contentH);
  }

  viewport.style.width = contentW + "px";
  viewport.style.height = contentH + "px";
  viewport.style.position = "absolute";
  viewport.style.left = "50%";
  viewport.style.top = "50%";
  viewport.style.transform = "translate(-50%, -50%) scale(" + scale + ")";
  viewport.style.transformOrigin = "center center";
}

function renderDesign(document) {
  // ... validate root frame as today ...
  currentDesign = document;
  viewport.innerHTML = "";
  renderNode(document.root, viewport);
  applyFit();
}

function setViewport(size) {
  try {
    viewportSize = {
      width: Number(size.width) || 390,
      height: Number(size.height) || 844
    };
    applyFit();
  } catch (error) {
    postError(error && error.message ? error.message : error);
  }
}

window.__notiondiy = { setDesign: setDesign, setViewport: setViewport };
window.setDesign = setDesign;
window.setViewport = setViewport;
```

`getElementById("stage")` 必须存在；若保持单 `#viewport` 节点，可用外层 wrapper 在 JS 里创建一次（二选一，优先改 HTML 更清晰）。

- [ ] **Step 3:** 无法自动化测 JS；`swift build` 确保资源仍被拷贝。手动：稍后 Task 4 UI 验证。

- [ ] **Step 4: Commit** `feat(design): fit Design JSON into device viewport in renderer`

---

### Task 3: DesignWebView 传入 device

**Files:**
- Modify: `Sources/NotionDIY/Features/Design/DesignWebView.swift`

**Interfaces:**
- Consumes: `DesignPreviewDevice`
- Produces: `DesignWebView(design:device:onRendererError:)`；push `setDesign` + `setViewport`

- [ ] **Step 1: 扩展 API**

```swift
struct DesignWebView: NSViewRepresentable {
    let design: DesignDocument
    var device: DesignPreviewDevice = .phone
    var onRendererError: ((String) -> Void)?
    // ...
}
```

Coordinator 增加 `var device: DesignPreviewDevice = .phone`。

- [ ] **Step 2: pushDesignIfReady**

在 `setDesign` 成功后（或同一脚本串）调用：

```swift
func pushDesignIfReady() {
    guard isReady, let webView, let design else { return }
    // encode design as today...
    let w = device.size.width
    let h = device.size.height
    let script = """
    window.__notiondiy.setDesign(\(jsonString));
    window.__notiondiy.setViewport({ width: \(w), height: \(h) });
    """
    webView.evaluateJavaScript(script) { ... }
}
```

`updateNSView`：同步 `coordinator.device = device` 后 `pushDesignIfReady()`。

- [ ] **Step 3:** `swift build`

- [ ] **Step 4: Commit** `feat(design): pass preview device into DesignWebView`

---

### Task 4: DesignPreviewPane 分段 + 设备框 + pending 共用

**Files:**
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

**Interfaces:**
- Consumes: `DesignPreviewDevice`, `DesignWebView(design:device:)`
- Produces: 工具栏分段；`deviceChrome` 包装 WebView；pending 两侧同一 `@State previewDevice`

- [ ] **Step 1: L10n（en + zh）**

```
design.device.phone = Phone / 手机
design.device.tablet = Tablet / 平板
design.device.desktop = Desktop / 桌面
design.device.frameLabel = "%@ · %d×%d" / 同格式
```

（若项目用 `L10n.tr("key", args...)`，按现有重载。）

- [ ] **Step 2: Pane 状态与工具栏**

```swift
@State private var previewDevice: DesignPreviewDevice = .phone

// In previewToolbar, after title, before/after Spacer:
if showsDevicePicker {
    Picker("", selection: $previewDevice) {
        ForEach(DesignPreviewDevice.allCases, id: \.self) { device in
            Text(deviceTitle(device)).tag(device)
        }
    }
    .pickerStyle(.segmented)
    .frame(maxWidth: 280)
}

private var showsDevicePicker: Bool {
    store.selectedPageID != nil
        && (activeProposal != nil || store.designForSelectedPage() != nil)
        && store.selectedPageDesignIssue == nil
}
```

空态 / 仅选页 / 错误：不显示或 disabled（按 spec：不展示或禁用；实现选 **不展示**）。

- [ ] **Step 3: 设备框**

```swift
private func deviceChrome<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    let size = previewDevice.size
    return VStack(alignment: .leading, spacing: 8) {
        Text(L10n.tr(
            "design.device.frameLabel",
            deviceTitle(previewDevice),
            Int(size.width),
            Int(size.height)
        ))
        .font(.caption)
        .foregroundStyle(.secondary)

        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.15))
            )
    }
}
```

`designState` / `currentPane` 有设计时 / `proposalPane`：

```swift
deviceChrome {
    DesignWebView(design: design, device: previewDevice)
}
```

- [ ] **Step 4:** `swift build && swift run NotionDIYModelChecks`

- [ ] **Step 5: Commit** `feat(design): add device segmented control and chrome frame`

---

### Task 5: README + final verify

**Files:**
- Modify: `README.md`

- [ ] **Step 1:** 增加 M2-1 文档链接与范围要点（三档 Fit 预览、无 schema、非导出）

- [ ] **Step 2:**

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
```

期望：Model checks passed；launch 若因环境前台失败，记录于报告但不阻断若 build/checks 通过（与 M1D-2 相同处理）。

- [ ] **Step 3: Commit** `docs: note M2-1 multi-device preview in README`

---

## Spec Coverage

| Spec | Task |
|------|------|
| DesignPreviewDevice 尺寸 | 1 |
| Fit scale 纯函数 | 1 |
| JS setViewport + Fit | 2 |
| DesignWebView device | 3 |
| 分段 + 简易框 + 默认 Phone | 4 |
| Pending 共用 device | 4 |
| 空态不展示切换 | 4 |
| L10n | 4 |
| README + verify | 5 |
| 无 schema 变更 | 全任务遵守 |

## Self-Review Notes

- 无 TBD；Fit 数学 Swift/JS 对齐。
- `DesignWebView` 所有调用点需能编译：新增参数有默认 `.phone`。
- Pending 并排必须传入同一 `previewDevice`，不要每侧各自 `@State`。
