# M2-17 检查器字段补齐 + 编辑/播放 + 拖拽改位 — 设计

## 目标

工作区设计预览支持「编辑 / 播放」切换；编辑态下检查器可改齐已有视觉与交互字段，并可用拖拽改节点 `x`/`y`；写回仍走 `ProjectWorkspaceStore.updateDesignNode`，**不 bump Design schema**。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 实现路径 | Renderer 内拖拽 + bridge | 与选中/高亮同层，坐标与渲染一致 |
| 模式 | `edit` / `play`，默认 `edit` | 编辑与原型验证都要；不持久化 |
| 编辑态点击 | 始终 `selectNode`，不触发链接 | 编辑优先 |
| 播放态点击 | 同 M2-14：有链接且非 Option → 跳转；否则 / Option → 选中 | 保留预览导航 |
| 拖拽 | 仅编辑态；**须先选中**再拖；mouseup 写回；不 resize | 手感跃升，范围可控 |
| Root | 禁止拖 root frame | 避免整画板跑飞 |
| 死区 | 设计坐标位移小于 2 视为点击，不发 `moveNode` | 减少误移动 |
| Schema | **不 bump** | 只暴露/操作既有字段 |
| 写回 | `updateDesignNode` | 复用 dirty + 自动保存 |
| UI 状态 | `PreviewDeviceState.interactionMode` 等 | 延续 M2-14，避免 `@State` / CLT 宏问题 |

## 范围

1. **工具栏**：设备切换旁「编辑 / 播放」分段控件
2. **`renderer.js`**
   - `interactionMode`；`setInteractionMode("edit"|"play")`
   - 编辑态：单击选中；未选中时 pointerdown 只选中、不进入拖拽；已选非 root 上 pointer 拖动改 `left`/`top`；mouseup → `moveNode { nodeID, x, y }`
   - 播放态：保留现有链接 / Option+选中逻辑；不启用拖拽
   - Fit scale：指针位移除以当前 scale 再加到节点本地坐标
   - 拖动中只改 DOM；`pointerup` / `pointercancel` 才 post
3. **`DesignWebView`**：`onMoveNode`；`interactionMode` → `setInteractionMode`
4. **`DesignPreviewPane` / `PreviewDeviceState`**
   - 模式切换；`moveNode` 写回并刷新 `inspectorX` / `inspectorY`
   - 检查器扩展字段（见下）；播放态检查器只读展示
5. **ModelChecks**：renderer 源码含 `setInteractionMode`、`moveNode`、edit 分支（延续 `checkDesignInspectorRendererBridge` 风格）
6. **文档**：README 交付状态；剩余路线图勾选 M2-17

## 检查器字段

在现有 fill / text / 几何 / opacity / stroke 上增加：

| 字段 | 控件 | 规则 |
|------|------|------|
| `fontSize` | 数字 | `> 0`；空 = `nil`；**仅 `type == text` 显示** |
| `cornerRadius` | 数字 | `≥ 0`；空 = `nil`；**仅 `type == rect` 显示**（与 renderer 对齐） |
| `hoverFill` | 文本 | 同 fill（字面量或 `$token`）；空 = `nil` |
| `pressFill` | 文本 | 同 fill |
| `transitionMs` | 数字 | `≥ 0`；空 = `nil` |
| `linkURL` | 文本 | 原样存储；打开仍走 `effectiveLinkURL` |
| `linkPageID` | 文本 UUID | 合法 UUID 才写入；空 = `nil`；不校验目标页存在 |

非法数字不写回（保持文档旧值）。无令牌 picker。

## Bridge

| 方向 | 消息 | 载荷 |
|------|------|------|
| JS → Swift | `moveNode`（新） | `{ nodeID, x, y }`（与 Design JSON 本地坐标一致） |
| Swift → JS | `setInteractionMode`（新） | `"edit"` / `"play"` |
| 已有 | `selectNode` / `openPage` / `openURL` / `setSelectedNode` | 不变 |

## 模式行为摘要

| 行为 | 编辑 | 播放 |
|------|------|------|
| 单击 | 始终选中 | 有链接且非 Option → 跳转；否则选中 |
| 拖动 | 已选非 root：改位并写回 | 禁用 |
| 悬停/按下填充 | 可用 | 可用 |
| 检查器 | 可编辑 | 只读展示 |
| 光标 | grab / grabbing（可拖时） | 有链接 pointer |

## 非目标

- 拖拽改宽高、多选、旋转、对齐辅助线
- 阴影等新 schema 字段
- 令牌 picker / `responsive` 编辑 UI
- 组件库内部展开子节点编辑
- 统一 Undo 大改（属后续工作台体验 D）
- 导出 HTML / 评审包内的编辑模式（导出始终等价播放态）

## 验收

- 默认编辑态：点选 → 改新字段 → 预览更新；拖非 root 节点后检查器 x/y 一致
- 切播放：有链接节点单击跳转；Option+点击仍可选中
- 切回编辑：链接不跳转，可拖已选节点
- 窄窗与桌面窗均可切换模式并拖拽
- `swift build && swift run NotionDIYModelChecks`
