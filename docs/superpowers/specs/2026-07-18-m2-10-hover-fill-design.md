# M2-10 悬停态填充 — 设计

## 目标

节点可声明 `hoverFill`；预览与导出 HTML 在悬停时切换填充色，并带短过渡。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| Schema | v8 + `hoverFill` | 与 `fill` 同形（字面量或 `$token`） |
| 渲染 | renderer.js mouseenter/leave + CSS transition | 预览与导出同源 |
| 文本 | text 节点悬停改 `color` | frame/rect 改 `backgroundColor` |

## 非目标

- 完整交互状态机、按下态、关键帧动画、变体自动绑定 hover
