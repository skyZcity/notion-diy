# M1B-2 块拖拽排序与缩进设计

## 1. 目标

在 M1B-1 可编辑块编辑器之上，增加 Notion 式块拖拽：用户可通过左侧手柄拖动单个块（及其子树），在页面内重新排序，并通过水平偏移改变缩进层级。松手后一次结构变更进入统一撤销栈，并走现有自动保存。

完整 Notion 愿景保留，但本轮只交付 M1B-2。多选拖拽、跨页面拖拽、块内富文本、`@` 提及、全文搜索属于后续子阶段。

## 2. 已确认决策

- 范围：同级排序 + 拖拽改层级（接近 Notion）。
- 发起方式：仅左侧六点手柄；点文字仍编辑。
- 子树：父块拖动时整棵子树一起移动，相对缩进不变。
- 选择：只拖单个块（及其子树）；不做多选拖拽。
- 技术路线：SwiftUI `.draggable` / `.dropDestination`；落点解析为 `NotionDIYCore` 纯函数；提交复用现有 `BlockCommands.moveBlock`。
- 撤销：一次合法拖拽 = 一次 `moveBlock` = 一次文档撤销条目；拖前 flush 未提交草稿。
- 不做：整行拖、多选、跨页、拖到页面树、AppKit 自定义拖影、空操作产生撤销。

## 3. 用户体验

### 3.1 手柄

- 每块左侧显示六点手柄。
- 默认轻量；悬停或当前焦点块时更明显。
- 仅从手柄开始拖拽；文字区、类型徽章、任务勾选不受影响。
- 无障碍：中英文标签（如「拖动块」/「Drag block」）。

### 3.2 拖拽中

- 被拖块（视觉上代表整棵子树）半透明。
- 合法落点显示一条水平插入线。
- 指针相对目标行的水平偏移决定层级：
  - 对齐目标行 → 与目标同级（线在块上半/下半决定插在其前/后）。
  - 明显偏右约一档缩进宽 → 成为上方锚点块的最后一个子块。
  - 偏左 → 提升到更浅层级（最多提到根）。
- 禁止落到自身或其子孙上；非法区不显示有效插入线。

### 3.3 松手

- 合法 proposal → 调用 `moveBlock`；块与子树出现在新位置。
- 非法或与当前位置相同 → 无结构变更，块回原位观感。
- ⌘Z 一次还原到拖拽前。
- Tab / Shift-Tab 键盘缩进保留，与拖拽并存。

## 4. 架构

### 4.1 组件

| 单元 | 职责 |
|------|------|
| `BlockDragHandle` | 六点手柄 UI；发起 `.draggable`；不抢文字焦点 |
| `BlockEditorController` | 拖拽会话：`draggingBlockID`、`dropProposal`；拖前 flush |
| `BlockDropResolver` | 纯函数：扁平行 + 指针语义 → `newParentID` / `newPosition` 或 `nil` |
| `BlockEditorView` / `BlockEditorRow` | 插入线、半透明、drop 命中几何 |
| `ProjectWorkspaceStore` | `moveBlock(blockID:newParentID:newPosition:)` 包装现有命令 |

领域层不依赖 SwiftUI。UI 只调用命令与 resolver，不直接改 JSON。

### 4.2 状态

`BlockEditorController` 增补：

- `draggingBlockID: UUID?`
- `dropProposal: BlockDropProposal?`（目标 parent/position、指示线锚点行、缩进档）

`BlockDropProposal` 为值类型，可供 UI 与测试共用。

### 4.3 数据流

1. 手柄开始拖 → flush 当前草稿 → 设 `draggingBlockID`。
2. 拖动中 → 行几何命中 → `BlockDropResolver.resolve(...)` → 更新 `dropProposal`（仅 UI）。
3. 松手 → 若 proposal 合法且与当前位置不同 → `store.moveBlock` → 清会话；否则只清会话。
4. 自动保存仍用现有 500ms 防抖；`contentVersion` 仅在成功 `moveBlock` 时递增。

### 4.4 命令映射

| UI 动作 | 领域命令 |
|---------|----------|
| 拖拽松手（合法） | `BlockCommands.moveBlock` |
| 拖拽松手（非法/同位置） | 无 |
| ⌘Z | `undoLastBlockChange`（已有） |

`moveBlock` 已具备环检测（禁止新父为自身或子孙）与原子树变换；本轮不改其语义，只补 UI 与 resolver。

## 5. 落点解析规则

`BlockDropResolver` 输入：

- 扁平 DFS 行列表：每行含 `blockID`、`depth`、`parentID`、`indexAmongSiblings`、`childCount`
- 被拖块 ID（以及其当前 `parentID` / `indexAmongSiblings`，用于空操作判断与「移除后」下标校正）
- 命中行索引
- 行内垂直比例：上半 / 下半
- 水平缩进档：相对命中行的整数偏移（钳制到 -1 / 0 / +1）

输出：`{ newParentID: UUID?, newPosition: Int }` 或 `nil`。

规则（所有 `newPosition` 均按「被拖块已从树中移除之后」的兄弟下标计算，与 `BlockCommands.moveBlock` 一致）：

1. **同级（水平档 = 0）**  
   - 上半 → `newParentID = hit.parentID`，`newPosition = hit.indexAmongSiblings`（插在命中块前）。  
   - 下半 → 同父，`newPosition = hit.indexAmongSiblings + 1`（插在命中块后）。

2. **偏右一档（水平档 = +1）**  
   - 锚点固定为命中块：`newParentID = hit.blockID`，`newPosition =` 命中块在移除被拖块后的 `children.count`（成为最后一个子块）。  
   - 若命中块是被拖块自身或其子孙 → `nil`。

3. **偏左一档（水平档 = -1）**  
   - 若命中块已在根（`parentID == nil`）→ 忽略偏左，按规则 1 同级处理。  
   - 否则：找到命中块的父块位置，输出 `newParentID = grandparentID`，`newPosition = parentIndexAmongSiblings + 1`（提升到父块之后）。  
   - 更深偏左（-2 及以下）本轮钳制为 -1，不一次跳多级。

4. **非法**：`newParentID` 为被拖块自身或其子孙 → `nil`。

5. **空操作**：解析结果与被拖块当前 `(parentID, indexAmongSiblings)` 相同 → `nil`（不调用命令、不增版本）。

缩进档宽度与编辑器行缩进一致：每档 18pt（与现有 `depth * 18` 对齐）。水平档由指针 X 相对命中行正文起点的偏移除以 18 并四舍五入得到，再钳制到 `[-1, +1]`。

## 6. 数据与兼容

- 不新增 schema 版本；继续使用现有 `PageDocument` / `Block` / `PageUndoEntry`。
- 不新增持久化字段。
- 现有页面与样例块可直接拖拽。
- 损坏页面保持只读诊断，不进入拖拽。

## 7. 错误处理

- 非法落点：无有效插入线；松手无操作。
- `moveBlock` 返回失败：忽略，清除拖拽会话，不弹模态。
- 拖拽中切换页面、关闭项目或文档失效：取消拖拽并清除会话。
- 焦点/草稿：拖开始前 flush；拖拽中不提交与被拖块冲突的结构命令以外的编辑（与现有结构命令前 flush 策略一致）。

## 8. 验收

### 8.1 自动检查

- 同级上下换位后顺序正确
- 拖成上一块/命中块子块后 depth 与 parent 正确
- 拖出提升后回到更浅层级
- 带子树移动后子树相对结构不变
- 禁止拖入自身子孙（resolver 与命令双保险）
- 同位置松手不增加 `contentVersion`、不压撤销
- 一次拖拽后 ⌘Z 可还原
- 拖前未提交草稿会被 flush 再移动

### 8.2 UI 验收

- 手柄可拖；文字区点击仍可编辑
- 拖拽中插入线与缩进档可见
- 桌面窗口与 960×640 窄窗口下可用
- 中英文无障碍标签正确
- AI 面板与页面树在拖拽时仍可用（拖到它们上无效，松手取消）

## 9. 非目标

- 多选块拖拽
- 整行拖拽 / 修饰键整行拖
- 跨页面或拖到页面树
- 块内富文本 spans
- `@` 提及与搜索
- AppKit 级自定义拖影资源
- 重做栈（若 M1B-1 未交付则本轮仍不新增）

## 10. 后续子阶段

- M1B-3：块内富文本 spans
- M1B-4：`@` 提及与反向链接
- M1B-5：全文搜索
- 可选增强：多选拖拽、跨页移动
