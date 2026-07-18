# M2-16 项目组件库 — 设计

## 目标

跨设计文档共享组件：项目包 `components/*.json` 存放库定义；实例仍用 `componentID`，解析/校验时合并「项目库 ∪ 文档本地组件」。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 布局 | `components/<uuid>.json`，目录扫描 | 对齐 templates/plugins；不 bump ProjectManifest |
| 文档类型 | `DesignComponentDocument` schema v1 | 独立演进 |
| 合并规则 | 同 ID 时 document.components 覆盖库 | 页内覆盖不丢共享定义 |
| Design schema | 不 bump（仍 v12） | 实例形状不变，仅解析来源扩展 |
| UI | 预览栏「项目组件库」+ 发布按钮 | 最小可用；左侧树可后置 |

## 非目标

- 组件工作室器、跨项目库、在线市场、嵌套覆盖属性编辑
