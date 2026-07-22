# M2-18 设计局部编辑入撤销栈 — 设计

## 目标

检查器与拖拽对设计节点的写回进入现有 `designUndoStack`，菜单 ⌘Z 经 `undoLastMutation` 可撤销；检查器键入在短窗口内按「同节点 + 同字段族」合并为一条。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 栈 | 复用 `designUndoStack` / `DesignUndoEntry`（整文档 `previous`） | 与 ChangeSet undo 同路径 |
| 接线 | `ProjectWorkspaceStore.updateDesignNode` 推栈 | 检查器与拖拽共用 |
| 合并 | 可选 `DesignUndoCoalesceKey` + 400ms 窗口 | 避免逐键碎栈 |
| 拖拽 | `coalesceKey == nil`，每次一条 | 一次手势一次撤销 |
| 路由 | 既有 `lastMutationKind = .design` + 菜单 ⌘Z | 不改 App 菜单结构 |
| 持久化 | 不持久化（打开项目栈空） | 与现网一致 |
| Schema | **不 bump** | 仅运行时 undo |

## 范围

1. **Core**：`DesignUndoCoalesceKey`（fill / text / geometry / style / typography / cornerRadius / interaction，均带 `nodeID`）
2. **Store**：`updateDesignNode(id:coalesceKey:mutate:)`  
   - 成功写回前按规则推栈或合并  
   - 设置 `lastMutationKind = .design`  
   - `coalesceKey == nil` 时清除合并状态  
   - 撤销后清除合并状态
3. **UI**：`DesignPreviewPane` 各 `commitInspector*` 传入对应 key；`handleMoveNode` 传 `nil`
4. **ModelChecks**：合并窗口、nil key、undo 恢复
5. **文档**：README + remaining-roadmap 勾选 M2-18

## 推栈规则

在节点 mutate 成功应用前：

1. `previous = designDocuments[designID]`（完整文档快照）
2. 若 `coalesceKey != nil`，且等于 Store 内 `lastDesignUndoCoalesceKey`，且距 `lastDesignUndoPushAt` 小于 **0.4s**，且栈非空 → **不** `append`
3. 否则 `append(DesignUndoEntry(pageID:selectedPageID, previous:previous, boundDesignID:designID))`，裁剪至 `maxDesignUndoEntries`，更新 coalesce key / 时间戳
4. 应用节点变更；`lastMutationKind = .design`
5. `coalesceKey == nil` → 清除 coalesce 状态

撤销：继续 `DesignChangeSetApplier.undoLast` / `undoDesignChange`；成功后清除 coalesce 状态。

## 调用约定

| 调用 | coalesceKey |
|------|-------------|
| fill | `.fill(nodeID:)` |
| text | `.text(nodeID:)` |
| geometry（检查器 x/y/w/h） | `.geometry(nodeID:)` |
| style（opacity/stroke） | `.style(nodeID:)` |
| fontSize | `.typography(nodeID:)` |
| cornerRadius | `.cornerRadius(nodeID:)` |
| hover/press/transition/links | `.interaction(nodeID:)` |
| `handleMoveNode` | `nil` |

## 非目标

- 真·Redo 栈
- 令牌 / 组件库 / 响应式编辑 UI 的撤销
- 改块编辑 undo、数据库单元格撤销
- Design schema 变更或 undo 持久化
- 检查器播放态写回（仍 disabled）

## 验收

- 快速键入 fill → ⌘Z 一次回到改前
- 停顿超过 400ms 再改 → 可分两次撤销
- 拖一次 → ⌘Z 恢复原位置
- 拖完立刻改 fill → 两条独立（先撤 fill，再撤拖拽）
- ChangeSet 应用后的撤销行为不变
- 打开项目后 undo 栈为空
- `swift build && swift run NotionDIYModelChecks`
