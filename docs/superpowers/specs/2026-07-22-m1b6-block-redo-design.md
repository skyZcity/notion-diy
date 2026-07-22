# M1B-6 块编辑重做栈 — 设计

## 目标

块编辑 ⌘Z 后可用 ⌘⇧Z 重做；`redoStack` 挂在 `PageDocument` 但不写入磁盘；新块编辑清空 redo；菜单按 `lastMutationKind` 在设计/块 redo 间优先路由。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 栈位置 | `PageDocument.redoStack` | 与页级 undo 对称 |
| 持久化 | Codable **跳过** redo；decode 恒 `[]` | 避免 `.notdiy` 膨胀；重开清空可重做 |
| 条目 | 复用 `PageUndoEntry`（整页 blocks） | 与现有 undo 一致 |
| 新编辑 | `pushUndoSnapshot` 先清 redo | 标准行为 |
| 菜单 | `lastMutationKind` 优先，对侧栈兜底 | 与 undo 对称且避免点不动 |
| Schema | **不 bump** `PageDocument` | redo 不落盘 |

## 范围

1. **`PageDocument`**：`redoStack`；自定义 encode/decode；`pushUndoSnapshot` 清 redo
2. **`BlockCommands`**：`undoLastBlockChange` 推 redo；新增 `redoLastBlockChange`
3. **Store**：`redoLastMutation` 按 kind 路由；`redoBlockChange` 真正 redo 当前页
4. **ModelChecks**：清 redo、undo→redo、两步、编解码无 redo
5. **文档**：README + remaining-roadmap 勾选 M1B-6

## 栈语义

**`pushUndoSnapshot()`：**
1. `redoStack = []`
2. append 当前 blocks 到 `undoStack`，裁剪至 `maxUndoEntries`（20）

**`undoLastBlockChange`：**
1. pop `undoStack` → `entry`
2. 将当前 `blocks` 推进 `redoStack`（裁剪 20）
3. `blocks = entry.blocks`；`contentVersion += 1`

**`redoLastBlockChange`：**
1. pop `redoStack` → `entry`
2. 将当前 `blocks` 推进 `undoStack`（裁剪 20）
3. `blocks = entry.blocks`；`contentVersion += 1`
4. 经 Store `apply` 后 `lastMutationKind = .block`（既有 dirtyPageIDs 路径）

## 菜单路由（`redoLastMutation`）

```
switch lastMutationKind {
case .design:
  if designRedoStack 非空 → redoDesign
  else if 当前页 redoStack 非空 → redoBlock
  else no-op
case .block:
  if 当前页 redoStack 非空 → redoBlock
  else if designRedoStack 非空 → redoDesign
  else no-op
}
```

## 非目标

- 细粒度块命令历史
- 改设计 redo 核心语义（仅菜单与块共存）
- 把既有 `undoStack` 从页面文件中移除
- 云同步

## 验收

- 改块 → ⌘Z → ⌘⇧Z 恢复
- 两步撤销后可反序重做
- ⌘Z 后新编辑：redo 清空
- 保存重开：redo 为空；undo 行为与现网一致
- 设计/块 redo 按 kind 优先仍可用
- `swift build && swift run NotionDIYModelChecks`
