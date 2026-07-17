# M3-12 汇总（Rollup）属性 — 设计

## 目标

只读汇总列：基于本行的关联列，对目标库行做计数 / 求和 / 勾选计数 / 原文拼接。schema bump 到 v11。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 配置 | `rollupRelationPropertyID` + `rollupTargetPropertyID?` + `rollupAggregation` | 对齐 Notion 最小集 |
| 聚合 | `count` / `sum` / `checkedCount` / `showOriginal` | 覆盖关联闭环常见用法 |
| 存储 | 属性上配置；单元格不写结果 | 与公式一致 |
| 筛选 | 本轮不做 | 控制范围 |

## 非目标

- 百分比、日期最早/最晚、去重计数、双向 rollup 同步
