# M2-3 设计节点点击链接设计

## 1. 目标

为 `DesignNode` 增加可选 `linkURL`；预览与导出 HTML 中可点击打开链接。本轮不做多页跳转图、状态机、过渡动画。

## 2. 决策（自动推荐）

- 字段：`DesignNode.linkURL: String?`（http/https 或 `#` 锚点；空/非法则不可点）
- Schema：`DesignDocument.currentSchemaVersion = 2`；读 v1 时按 v2 解码（缺字段为 nil），打开后可升为 v2 写回（与块 schema 迁移类似：标记 dirty 或写时升版本）
- 渲染：有合法 URL 时 `cursor:pointer`；点击 `window.open(url, "_blank")`（导出与 WK 预览一致）。WK 内可通过 bridge 可选——本轮统一用 JS `window.open`（WK 可能拦截；若预览打不开，bridge 到 `NSWorkspace.shared.open`）
- **预览采用 bridge**：JS `post("openURL", { url })` → App `NSWorkspace.shared.open(URL)`；导出 HTML 用 `window.open`/`location.assign`
- Sample：示例画板某个 rect 带 `https://example.com`
- AI 整份替换已能携带 `linkURL`（无需新 tool）
- 无交互编辑器 UI（不靠检查器改链接；靠 AI 或后续）

## 3. 校验

- `linkURL` 若非 nil：去空白后非空；允许 `http://` `https://` 或以 `#` 开头；其他 → validation warning 或 strip？本轮：**非法则视为 nil（解码后 normalize）或 validate 失败**。选 **normalize：非法 URL 导出/渲染时忽略点击**，decode 保留字符串但 `effectiveLinkURL` 计算为 nil。

## 4. 验收

- ModelChecks：v1 JSON 无 linkURL 可解码为 v2；带 linkURL round-trip；sample 含链接
- 导出 HTML 含 linkURL；手动点链（检查）
- build + ModelChecks

## 5. 非目标

- 页间 prototype 跳转、热区工具、过渡、组件变体
- 检查器编辑 linkURL
