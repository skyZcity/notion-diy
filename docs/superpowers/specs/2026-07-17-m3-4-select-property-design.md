# M3-4 Select 属性与多状态看板 — 设计

## 目标

增加 `select` 属性类型（选项列表 + 单元格选中项），看板可按 select 列分多栏，表格内用选择器编辑。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 选项存储 | `DatabaseProperty.options: [DatabaseSelectOption]` | 选项属列定义 |
| 单元格 | `DatabaseCellValue.selectOptionID` | 稳定引用 |
| Schema | bump 到 v4 | 新类型与字段 |
| 看板分组 | checkbox **或** select | 向后兼容 M3-3 |
| 默认库 | 增加 Status（Todo/Doing/Done），默认看板分组用 Status | 多状态立即可用 |
| 筛选 | `optionEquals`（可选） | 与 select 对齐 |
| 拖拽 | 仍不做；菜单/按钮移栏 | 保持简单 |

## 模型

```text
DatabaseSelectOption { id, name, position }
DatabasePropertyType.select
DatabaseProperty.options
DatabaseCellValue.selectOptionID
DatabaseBoardColumn { id, title, rows, destinationValue }
```

## 非目标

- 多选 select、颜色主题、选项编辑器完整 CRUD UI、日历
