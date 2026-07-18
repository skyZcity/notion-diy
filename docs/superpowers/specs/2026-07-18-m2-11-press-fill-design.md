# M2-11 按下态填充 — 设计

## 目标

节点可声明 `pressFill`；预览与导出 HTML 在按下时切换填充色，并与现有 `hoverFill` 组合。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| Schema | v9 + `pressFill` | 与 `fill`/`hoverFill` 同形 |
| 状态优先级 | press > hover > base | 按下覆盖悬停 |
| 渲染 | mousedown/mouseup/mouseleave | 预览与导出同源 |

## 非目标

- 触控长按、键盘按下态、完整状态机 DSL
