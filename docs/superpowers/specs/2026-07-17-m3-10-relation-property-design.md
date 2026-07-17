# M3-10 关联属性 — 设计

## 目标

数据库列可引用本库或其他库中的行（多选），表格中编辑与持久化；不 bump `ProjectManifest`。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| Schema | `DatabaseDocument` v9 | 新增属性类型与单元格字段 |
| 目标库 | `relatedDatabaseID`；`nil` 或等于本库 id = 自关联 | 覆盖同库与跨库 |
| 单元格 | `relatedRowIDs: [UUID]` | 有序多选；断链保留 ID |
| 筛选 | 本轮不做 | 控制范围 |
| 反向关联 | 不做 | 单边存储即可 |

## 非目标

- 汇总（rollup）、双向同步、页面提及式关联块
