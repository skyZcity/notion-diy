# M3-2 数据库筛选与排序 — 设计

## 目标

在 M3-1 表格之上增加可持久化的默认筛选与单列排序，打开数据库页即可按上次条件查看行。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 存放位置 | `DatabaseDocument.filters` + `sort` | 单默认视图，不做多视图 |
| Schema | bump 到 v2；加载时 v1→v2 | 新字段需明确迁移 |
| 多筛选 | AND | 最小可用 |
| 排序 | 单属性升/降 | 避免复合排序复杂度 |
| 运算符 | text/title: `contains`；number: `equals`；checkbox: `isChecked` / `isUnchecked` | 覆盖当前四类属性 |
| 缺失属性 | 查询时忽略无效规则 | 删列后不炸 |

## 模型

```text
DatabaseFilter { id, propertyID, op, textValue?, numberValue? }
DatabaseSort { propertyID, ascending }
DatabaseDocument { …, filters: [DatabaseFilter], sort: DatabaseSort? }
```

查询：`DatabaseQuery.visibleRows(in:)` = filter → sort → 无 sort 时按 `position`。

## UI

- 工具栏：筛选（按列添加/清除）、排序（按列升/降、清除）
- 表格只渲染 `visibleRows`；空态区分「无行」与「被筛选掉」

## 非目标

- 多视图保存、OR 组合、相对日期、看板
