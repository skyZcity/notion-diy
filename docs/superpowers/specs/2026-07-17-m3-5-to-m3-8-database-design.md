# M3-5～M3-8 数据库能力连推 — 设计

## 范围

| 里程碑 | 内容 |
|--------|------|
| M3-5 | `date` 属性 + 日期筛选/排序 |
| M3-6 | 日历视图（按日期列铺月历） |
| M3-7 | Select 选项增删改 |
| M3-8 | 命名多视图（保存 viewKind/筛选/排序/分组） |

## Schema

- `DatabaseDocument.currentSchemaVersion = 8`
- 接受加载 `1...8`；缺省字段 decode 兜底
- 无 `views` 的旧文档：打开时合成一个「默认」视图

## 模型要点

```text
DatabasePropertyType.date
DatabaseCellValue.date: Date?
Filter: dateOn / dateBefore / dateAfter + dateValue
DatabaseViewKind.calendar
calendarDatePropertyID
DatabaseSavedView { id, name, viewKind, filters, sort, boardGroup*, calendarDate* }
views + activeViewID
```

工作副本仍用文档顶层 `filters/sort/viewKind/...`；变更时写回 `activeView`。

## 非目标

- 拖拽看板、重复事件、公式、关联、云同步
