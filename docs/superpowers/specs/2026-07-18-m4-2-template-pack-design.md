# M4-2 模板包导入/导出 — 设计

## 目标

把项目内本地模板导出为可移植文件，并在另一项目中导入；纯本地，无市场/云。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 格式 | 单文件 JSON `.notdiytpl` | 比目录包更易分享；与现有 Encoder 一致 |
| 内容 | `TemplatePackDocument` 含多个 `TemplateDocument` | 一次导出一组 |
| 导入 | 始终分配新 template ID | 避免与现有模板冲突 |
| Manifest | 不 bump | 仅 templates/ 脏写 |

## 非目标

- 模板市场、签名校验、加密、带 Design 资源的打包
