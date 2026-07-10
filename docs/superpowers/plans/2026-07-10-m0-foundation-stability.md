# M0 Foundation Stability Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让 NotionDIY 从终端和 Xcode 启动时都可靠显示可聚焦的 macOS 窗口，并补齐可重复的启动检查与开发说明。

**Architecture:** 保持现有 Swift Package 和 SwiftUI `App` 入口，在主视图出现后通过一个只执行一次的 AppKit 激活视图设置 `.regular` activation policy、激活应用并将窗口置前。使用独立 shell 检查脚本启动编译产物，并通过 System Events 验证进程可见且位于前台。

**Tech Stack:** Swift 6、SwiftUI、AppKit、Swift Package Manager、zsh、AppleScript

---

## Scope

本计划只实现已批准设计中的 M0 启动稳定性部分：

- 为当前“进程存在但窗口不可见”建立可重复失败检查。
- 实现终端裸可执行文件启动时的 AppKit 激活适配。
- 验证构建、模型检查和窗口启动。
- 编写项目启动和常见问题说明。

页面树、块编辑器、AI Provider、Design JSON 和 WKWebView 属于后续独立计划。

当前目录不是 Git 仓库，因此本计划不包含会失败的 `git commit` 步骤。初始化版本控制后，应按任务边界分别提交。

## File Map

- Create: `Scripts/check-app-launch.sh` — 构建并启动应用，验证目标进程可见且为前台应用。
- Create: `Sources/NotionDIY/App/AppActivationView.swift` — 在 SwiftUI 窗口出现后执行一次 AppKit 激活。
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift` — 把激活视图附加到工作区根视图。
- Create: `README.md` — 记录环境要求、启动、检查命令和 SwiftPM GUI 说明。
- Verify: `Tests/NotionDIYModelChecks/main.swift` — 现有模型检查保持通过，无需为 UI 生命周期加入领域模型测试。

### Task 1: 建立可重复的启动失败检查

**Files:**
- Create: `Scripts/check-app-launch.sh`

- [ ] **Step 1: 创建启动检查脚本**

写入以下内容：

```bash
#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

swift build
BIN_DIR="$(swift build --show-bin-path)"
LOG_FILE="${TMPDIR:-/tmp}/notion-diy-launch-check.log"

"$BIN_DIR/NotionDIY" >"$LOG_FILE" 2>&1 &
APP_PID=$!

cleanup() {
    kill "$APP_PID" 2>/dev/null || true
    wait "$APP_PID" 2>/dev/null || true
}
trap cleanup EXIT

for _ in {1..50}; do
    if ! kill -0 "$APP_PID" 2>/dev/null; then
        echo "FAIL: NotionDIY exited before showing a window."
        print -r -- "Application log: $LOG_FILE"
        exit 1
    fi

    STATUS="$(osascript - "$APP_PID" <<'APPLESCRIPT'
on run argv
    set targetPID to item 1 of argv as integer

    tell application "System Events"
        set matchingProcesses to every process whose unix id is targetPID
        if (count of matchingProcesses) is 0 then
            return "missing"
        end if

        tell item 1 of matchingProcesses
            if visible is true and frontmost is true then
                return "ready"
            end if
        end tell
    end tell

    return "hidden"
end run
APPLESCRIPT
)"

    if [[ "$STATUS" == "ready" ]]; then
        echo "PASS: NotionDIY is visible and frontmost."
        exit 0
    fi

    sleep 0.1
done

echo "FAIL: NotionDIY stayed hidden or never became frontmost."
print -r -- "Application log: $LOG_FILE"
exit 1
```

- [ ] **Step 2: 添加执行权限**

Run:

```bash
chmod +x Scripts/check-app-launch.sh
```

Expected: 命令退出码为 0。

- [ ] **Step 3: 运行脚本并确认修复前失败**

先关闭之前手工启动的 NotionDIY 进程，避免旧进程干扰检查；脚本只会管理它自己启动的 PID。

Run:

```bash
Scripts/check-app-launch.sh
```

Expected:

```text
FAIL: NotionDIY stayed hidden or never became frontmost.
```

此失败证明检查覆盖了已经观察到的根因：进程存活，但 activation policy 没有让它成为可见的前台 GUI 应用。

### Task 2: 实现一次性的应用激活

**Files:**
- Create: `Sources/NotionDIY/App/AppActivationView.swift`
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift`
- Test: `Scripts/check-app-launch.sh`

- [ ] **Step 1: 创建激活视图**

写入：

```swift
import AppKit
import SwiftUI

struct AppActivationView: View {
    @State private var hasActivated = false

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onAppear {
                guard !hasActivated else {
                    return
                }

                hasActivated = true

                DispatchQueue.main.async {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first?.makeKeyAndOrderFront(nil)
                }
            }
    }
}
```

`onAppear` 保证 SwiftUI 已开始创建窗口；`DispatchQueue.main.async` 把置前动作延迟到当前渲染周期之后；`hasActivated` 避免视图再次出现时抢夺焦点。

- [ ] **Step 2: 把激活视图挂到根工作区**

将 `NotionDIYApp.body` 中的窗口内容改为：

```swift
WindowGroup {
    PrototypeWorkspaceView()
        .frame(minWidth: 960, minHeight: 640)
        .background {
            AppActivationView()
        }
}
```

其余 `.windowStyle` 和 `.commands` 保持不变。

- [ ] **Step 3: 构建应用**

Run:

```bash
swift build
```

Expected: 输出以 `Build complete!` 结束，退出码为 0。

- [ ] **Step 4: 运行启动回归检查**

Run:

```bash
Scripts/check-app-launch.sh
```

Expected:

```text
PASS: NotionDIY is visible and frontmost.
```

- [ ] **Step 5: 手工检查窗口生命周期**

Run:

```bash
swift run NotionDIY
```

Expected:

- 主窗口在前台出现。
- NotionDIY 出现在 Dock 和 `⌘Tab` 应用切换器中。
- 点击窗口后按钮可以获得交互焦点。
- 关闭主窗口不会留下一个无法重新显示的隐藏窗口。

### Task 3: 补齐开发与启动文档

**Files:**
- Create: `README.md`

- [ ] **Step 1: 编写 README**

写入：

```markdown
# NotionDIY

NotionDIY 是一个原生、本地优先的 macOS 知识与原型工作台。产品方向和架构见：

- `docs/superpowers/specs/2026-07-10-notion-diy-product-design.md`
- `docs/superpowers/plans/2026-07-10-m0-foundation-stability.md`

## 环境要求

- macOS 15 或更高版本
- Swift 6
- Xcode 16 或对应版本的 Command Line Tools

## 启动

在项目根目录运行：

```bash
swift run NotionDIY
```

也可以在 Xcode 中打开 `Package.swift`，选择 `NotionDIY` scheme 后按 `⌘R`。

## 验证

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
```

`Scripts/check-app-launch.sh` 会短暂启动应用，并验证窗口是否可见且位于前台。

## SwiftPM GUI 说明

当前开发目标是 Swift Package executable。终端直接运行的裸可执行文件不会像标准 `.app` bundle 一样自动获得前台 GUI 激活，因此应用入口包含一次性的 AppKit activation 适配。正式分发版本仍应构建带 Info.plist、图标、bundle identifier 和签名的标准 `.app` bundle。

## 项目结构

- `Sources/NotionDIY/App/`：应用入口、窗口与命令
- `Sources/NotionDIY/Features/Prototype/`：AI 对话、预览和文件树
- `Sources/NotionDIY/DesignSystem/`：共享视觉组件
- `Sources/NotionDIYCore/Domain/`：独立于 UI 的领域模型
- `Tests/NotionDIYModelChecks/`：当前环境可运行的模型检查
```

- [ ] **Step 2: 检查 README 中的命令**

依次运行：

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
```

Expected:

- 构建以 `Build complete!` 结束。
- 模型检查输出 `Model checks passed`。
- 启动检查输出 `PASS: NotionDIY is visible and frontmost.`。

### Task 4: 最终回归与交付检查

**Files:**
- Verify: `Package.swift`
- Verify: `Sources/NotionDIY/App/NotionDIYApp.swift`
- Verify: `Sources/NotionDIY/App/AppActivationView.swift`
- Verify: `Scripts/check-app-launch.sh`
- Verify: `README.md`

- [ ] **Step 1: 清理本轮手工启动的应用进程**

只关闭本轮检查产生、仍在运行的 NotionDIY 实例，不影响其他应用。

- [ ] **Step 2: 执行完整自动验证**

Run:

```bash
swift build && swift run NotionDIYModelChecks && Scripts/check-app-launch.sh
```

Expected:

```text
Build complete!
Model checks passed
PASS: NotionDIY is visible and frontmost.
```

- [ ] **Step 3: 验证两种窗口尺寸**

手工将窗口分别调整到：

- 桌面尺寸：至少 1440 × 900。
- 窄窗口：960 × 640，即当前声明的最小尺寸。

Expected: 左侧聊天、中央预览和右侧文件树均存在；没有启动遮罩、空白窗口或不可恢复的焦点问题。

- [ ] **Step 4: 记录非阻塞环境警告**

若构建仍输出 Command Line Tools 中不存在的 framework search path 警告，但退出码为 0，不把它误判为当前无窗口问题。标准 `.app` 打包、签名和分发在后续发布计划中单独处理。

## Follow-up Plans

完成 M0 后，按以下顺序分别编写和审批实施计划：

1. M1A：本地项目包、页面树和基础块模型。
2. M1B：原生块编辑器、自动保存和全文搜索。
3. M1C：AI Provider 适配器、Keychain 和结构化 ChangeSet。
4. M1D：Design JSON 与 WKWebView 单画板预览。
5. M2：多设备画板、交互与 HTML/CSS/JavaScript 导出。
6. M3：数据库、关系、公式、表格、看板和日历。
