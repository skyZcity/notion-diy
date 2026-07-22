# M2-19 设计撤销的重做栈 — 设计

## 目标

设计侧撤销可 ⌘⇧Z 重做；任意新设计写回清空 redo；不持久化；不 bump Design schema。块编辑 redo 仍为空操作。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 范围 | 仅设计 redo | 紧贴 M2-18；块 redo 后续 |
| 结构 | `designRedoStack` 与 undo 对称 | 少改现有推栈语义 |
| 条目 | `DesignRedoEntry`（整文档快照） | 与 `DesignUndoEntry` 一致 |
| 新编辑 | 推 undo 前清空 redo | 标准编辑器行为 |
| 菜单 | redo 栈非空则设计 redo，否则 no-op | 避免 `lastMutationKind` 挡掉可重做设计 |
| 持久化 | 不持久化 | 与 undo 一致 |
| Schema | **不 bump** | 仅运行时栈 |

## 范围

1. **Core**：`DesignRedoEntry`；`ProjectState.designRedoStack`（上限 20）；扩展 `undoLast` 推 redo；新增 `redoLast`
2. **推 undo 清 redo**：`DesignLocalEditor.updateNode`、`DesignChangeSetApplier.apply`
3. **Store**：`redoDesignChange` / `redoLastMutation`；成功后清 coalesce；菜单 `redoBlockChange` 转发
4. **ModelChecks**：单步、两步、新编辑清 redo、ChangeSet 路径
5. **文档**：README + remaining-roadmap 勾选 M2-19

## 条目

```swift
public struct DesignRedoEntry: Equatable, Sendable {
    public var pageID: UUID
    /// 被撤销掉的那一版；`nil` = 撤销后页曾无设计，redo 应再次清除绑定
    public var document: DesignDocument?
    public var boundDesignID: UUID
}
```

## Undo（扩展）

1. pop `designUndoStack` → `entry`
2. 捕获当前文档（页 `designID` 对应文档，或 `nil`）
3. push `DesignRedoEntry(pageID:document:boundDesignID:)`，裁剪至 `maxDesignUndoEntries`
4. 按现逻辑恢复 `entry.previous`
5. `lastMutationKind = .design`；Store 清 coalesce

## Redo

1. pop `designRedoStack`
2. 将当前态推入 `designUndoStack`（`previous` = 当前文档或 nil，`boundDesignID` = redo 条目的 boundDesignID）
3. 若 `document != nil`：写入并绑定；否则清除绑定与 `boundDesignID` 文档
4. `lastMutationKind = .design`；清 coalesce；标记脏设计

## 清空 redo

凡 `designUndoStack.append`（LocalEditor 非 coalesce 命中时、ChangeSet `apply`）之前：`designRedoStack = []`。  
Coalesce 命中（不 append undo）**不清** redo（无新历史点）。

## 菜单路由

`redoBlockChange` → `redoLastMutation()`：  
- `designRedoStack` 非空 → `redoDesignChange()`  
- 否则 no-op（块 redo 本轮不做）

## 非目标

- 块编辑 redo
- 统一块+设计命令历史
- undo/redo 持久化
- Design schema 变更

## 验收

- 改 fill → ⌘Z → ⌘⇧Z 恢复
- 两步撤销后可按反序重做两步
- ⌘Z 后新编辑：redo 清空，⌘⇧Z 无效
- ChangeSet 应用 → ⌘Z → ⌘⇧Z 恢复绑定/文档
- 打开项目栈空；块 ⌘⇧Z 仍无效果
- `swift build && swift run NotionDIYModelChecks`
