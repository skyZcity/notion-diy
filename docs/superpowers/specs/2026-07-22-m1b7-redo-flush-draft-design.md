# M1B-7 Redo 前 flush draft — 设计

## 目标

⌘⇧Z 与 ⌘Z 一样先提交当前块 draft，再执行 redo，避免未落盘输入盖住重做结果。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 实现 | `BlockEditorController.redo()` 对称 `undo()` | 逻辑集中、可复用 flush |
| 接线 | focused `BlockEditorCommandActions.redo` → `controller.redo()` | 菜单 ⌘⇧Z 同源 |
| Schema | 无变更 | 纯 UI/控制器行为 |
| 测试 | 无新 ModelCheck（flush 依赖 UI 状态） | 用既有 build/checks 回归 |

## 范围

1. `BlockEditorController.redo()`：
   ```swift
   func redo() {
       flushDraft(for: focusedBlockID)
       store?.redoBlockChange()
   }
   ```
2. `BlockEditorView`：`redo: { controller.redo() }`（替换直接 `store.redoBlockChange()`）
3. README + remaining-roadmap 勾选 M1B-7

## 非目标

- 预览/检查器快捷键
- 改块或设计 redo 栈语义
- Store 层 flush（draft 只存在于 Controller）

## 验收

- 块焦点内有未提交 draft 时：⌘Z → ⌘⇧Z，结果与先失焦再 redo 一致（draft 已写入或不该残留）
- Undo 行为不变
- `swift build && swift run NotionDIYModelChecks`
