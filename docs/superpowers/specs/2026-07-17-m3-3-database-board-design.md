# M3-3 数据库看板视图 — 设计

## 目标

在筛选/排序结果上提供看板视图：按勾选列分成「未勾选 / 已勾选」两栏，卡片显示标题，可一键移栏。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 分组键 | 仅 checkbox 属性 | 当前无 select；Done 列即可用 |
| 默认分组 | `boardGroupPropertyID` 或第一个 checkbox | 新建库有 Done |
| 视图切换 | `viewKind: table \| board` 持久化 | 重开保持 |
| Schema | bump 到 v3 | 新字段 |
| 拖拽 | 本切片不做；按钮移栏 | 降低交互复杂度 |
| 筛选排序 | 看板沿用 `DatabaseQuery.visibleRows` | 与表格一致 |

## 模型

```text
DatabaseViewKind { table, board }
DatabaseDocument { …, viewKind, boardGroupPropertyID? }
DatabaseBoard.columns(in:) -> [未勾选栏, 已勾选栏]
```

## UI

- 工具栏分段：表格 / 看板
- 看板：可选分组勾选列；两栏卡片列表；「移到另一栏」
- 无 checkbox 时提示添加勾选列

## 非目标

- select 属性、多列自定义状态、拖拽、日历
