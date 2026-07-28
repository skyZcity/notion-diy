# NotionDIY 项目进度与优化建议

> 审查日期：2026-07-26  
> 审查范围：当前 `main`、未提交工作区、SwiftUI 工作区壳层、块编辑器、AI 工具调用、Design JSON 解码与修复、现有 ModelChecks  
> 结论口径：区分“功能已存在”“当前正在开发”“已验证可交付”，不以 README 勾选数量代替产品成熟度

## 一、结论摘要

NotionDIY 已经完成了相当广的本地功能闭环，但目前不适合继续横向增加功能。项目正处在“功能堆叠基本完成、需要进入稳定性与系统化收敛”的阶段。P0 稳定性问题已于 2026-07-26 完成修复和复验；P1 三段式工作区和共享表面已经落地，但仍保留桌面视觉矩阵、proposal 运行时状态、实际导出触发和块拖放验收债务，当前状态为 **Partial**。P2 JSON 契约、编译器、四态结果、语义快照、受控 HTML 路由，以及 1440×900 / 900×700 卡片视觉和键盘焦点验收均已完成；独立复审发现的 token 引用、解码诊断和 HTML 工具边界问题也已修复，当前状态为 **Complete**。

当前最重要的三件事：

1. **收尾 P1 验收债务。** 三段式第一屏已落地；在 1440×900 补齐桌面 Light/Dark 两行，并验证 AI proposal 三类运行时状态、五类导出实际触发和块拖放，避免把补充截图或“入口存在”误写成完整交付。
2. **守住 P2 契约边界。** 后续解析能力通过 IR 版本、编译器校验、fixture 和 diagnostics 演进，不再回到截断补全或语义猜测。
3. **补齐 P3 发布质量。** 当前已有构建、模型检查、启动检查和人工 smoke 基线，后续仍需要 UI 自动化、性能长期基线、签名与公证。

建议立即冻结新功能 1 个收敛周期，按“P0 稳定性 → P1 工作区统一 → P2 JSON 契约重构 → P3 发布质量”推进。

## 二、当前开发进度

### 2.1 总体状态

| 维度 | 当前判断 | 说明 |
|---|---|---|
| 功能广度 | 中高 | 本地项目、块编辑、搜索、AI、Design、数据库、模板、导出与打包均已有实现 |
| 主路径清晰度 | 中 | 第一屏已收敛为文件树辅助、AI 对话与 Preview 主舞台；Content Editor 通过模式进入 |
| 运行稳定性 | P0 已解除 | P0 历史复验为 0.2%；最新 P1 参考项目空闲 CPU 为 0.0% |
| 视觉成熟度 | 中 | 三段式布局和共享表面已落地；紧凑矩阵通过，桌面 1440×900 仍待复验 |
| JSON 语法兼容性 | 中高 | 新生成路径使用 Design IR v1；旧完整文档仅在安全兼容边界内读取 |
| JSON 语义准确性 | 中高 | 四态结果可解释；高风险截断/歧义输入拒绝；关键 fixture 使用 golden semantic snapshot |
| 自动化验证 | 中高 | `swift build`、ModelChecks 与启动检查通过；15 个 fixture 有固定四态统计；P2 桌面/窄窗视觉和键盘验收通过 |
| 发布就绪度 | 未就绪 | 本地 `.app` 可打包，但稳定性、视觉、签名/公证仍未达到交付标准 |

**当前阶段判断：** 功能原型后期，产品化收敛进行中；P1 Partial，P2 Complete。

### 2.2 已提交基线

当前 `main` 最近的已提交工作主要集中在：

- 原生四栏工作区、栏位显隐、独占和宽度持久化；
- 主题语义色、系统材质和克制的 Glass 容器；
- 块编辑器选中态与类型标签；
- 本地 `.app`、UTI 和应用图标；
- README 中列出的本地项目、Design、数据库、模板、导出和代码生成闭环。

这些能力可以视为“已经进入仓库基线”，但不应直接等同于已经完成桌面/窄窗视觉验收。

### 2.3 审查时的未提交工作（历史快照）

审查时工作区包含：

- 49 个已跟踪文件修改；
- 18 个未跟踪项；
- 已跟踪文件净变化约为 4,388 行新增、337 行删除。

正在开发的主要方向包括：

- AI 普通对话与工具调用统一流式处理；
- 请求、SSE 响应与 token 信息的会话日志；
- 多工具调用累积；
- Design JSON 失败样本修复；
- HTML Design 提案与 JSON/HTML 对比；
- 页面总览、Design 树编辑、批量选择等编辑能力；
- 滚动条与多处工作区界面调整。

因此，README 中的“完成”状态目前偏乐观。更准确的表达应是：

- 已提交基线：功能范围已覆盖；
- 当前工作区：正在做较大规模整合；
- 发布状态：尚未完成稳定性和视觉收敛验收。

## 三、P0 阻塞问题：工作区打开后高 CPU（已解决）

### 3.1 复现与证据

本次审查完成了以下只读验证：

- 初始空状态可以正常启动；
- 打开现有 `.notdiy` 项目后，进程持续约 98% CPU；
- 16 秒内无法取得可访问的工作区界面状态；
- 3 秒进程采样显示主线程持续执行 SwiftUI AttributeGraph 更新。

热点调用链集中在：

```text
SwiftUI update
  → BlockTextInput.updateNSView
  → NSTextStorage.setAttributedString
  → textViewDidChangeSelection
  → BlockEditorController.updateSelection
  → @Published typingMarks / selection state
  → SwiftUI update
```

### 3.2 根因判断

强证据表明问题不是项目加载 IO，而是 AppKit 文本控件与 SwiftUI 状态之间的反馈循环：

- 富文本展示值与模型值比较后持续被判断为不同；
- `setAttributedString` 会触发选择区变化；
- 选择区回调会再次发布状态，即使值没有实质变化；
- 发布状态使 SwiftUI 再次调用 `updateNSView`；
- 循环持续发生，阻塞主线程。

### 3.3 修复要求

修复时应同时满足：

- `updateNSView` 只在语义内容真正变化时写入 `NSTextStorage`；
- 程序性文本/选区同步期间抑制 delegate 回调；
- `updateSelection`、`typingMarks`、锚点等状态在新旧值相同时不发布；
- 富文本比较应忽略仅用于展示的字体、颜色和 mention live title；
- 增加“打开默认项目后主线程进入空闲”的可执行检查。

**验收线：**

- 打开参考项目后 3 秒内可交互；
- 空闲 CPU 回落到 10% 以下；
- 输入、IME、选区、格式栏与撤销重做仍正常；
- 桌面尺寸与窄窗各运行一次。

### 3.4 2026-07-26 修复结果

本轮已完成：

- 富文本增加忽略展示属性和 mention live title 的语义比较；
- 富文本程序性回写使用事务标记抑制 delegate 回调；
- 富文本更新不再在每次 SwiftUI 刷新时重置整段字体；
- selection、anchor、frame 和 typing marks 增加相等值保护；
- 原参考项目打开 4 秒后进程 CPU 为 0.2%；
- 桌面和窄窗均可打开，临时项目副本完成输入、选区、粗体/斜体/代码、页面提及、撤销和重做 smoke。

P0 修复没有改变 `.notdiy` 存储结构。

## 四、整体样式问题诊断

### 4.1 不是配色问题，而是主次关系不清

当前壳层默认同时展示：

```text
页树 | 块编辑器 | Design 预览 | AI
```

四块内容都在争夺横向空间，每一块内部又有自己的标题、工具栏、卡片、检查器和状态提示。结果是：

- 桌面宽度下仍显拥挤；
- 预览和 AI 这两个核心区没有形成主舞台；
- 窄窗只能依赖压缩或手动隐藏栏位；
- 工具栏动作数量过多，层级与频率不匹配；
- 页面编辑、Design 编辑、AI 生成和数据库管理像四个产品同时出现在第一屏。

这也是“整体样式拉胯”的主要来源：视觉系统无法弥补信息架构没有主次。

### 4.2 DesignSystem 覆盖不足

当前 DesignSystem 主要包括：

- 3 个间距：8 / 12 / 16；
- 5 个语义背景色；
- 选中态与 secondary fill；
- `GlassPanel`、`ChromeCard`、`IconPill`；
- 滚动条桥接。

业务层仍有大量：

- `spacing: 2/3/4/6/8/10/12/14/16`；
- 独立的 `padding`；
- 独立的 6/8/10/12/14/18 圆角；
- 页面内自定义卡片、错误条、输入框、菜单和 toolbar；
- 相似但不共用壳层的三类 ChangeSet 卡片。

粗略扫描发现，业务界面中仍有约 250 处硬编码间距/圆角表达，而 `WorkspaceChrome` 令牌的实际引用约 37 处。当前“有设计系统”，但还没有形成设计系统约束。

### 4.3 超大 View 文件放大了不一致

当前几个关键文件体量：

| 文件 | 行数约 | 同时承担的职责 |
|---|---:|---|
| `AIChatPanel.swift` | 1,431 | Store、请求编排、fallback、日志、消息、composer、错误 UI |
| `DesignPreviewPane.swift` | 1,490 | toolbar、设备、对比、WebView、检查器、token、导出、树编辑 |
| `BlockEditorRow.swift` | 847 | 行样式、富文本桥接、输入、选区、快捷键、滚动 |

文件过大使每次新增功能更容易直接在局部写一个新样式，而不是复用统一组件。

## 五、推荐的界面统一方案

### 5.1 三种方案

#### 方案 A：继续做局部视觉扫尾

做法：继续替换颜色、圆角、padding 和 Glass。

- 优点：改动小、短期截图变化明显；
- 缺点：四栏竞争和组件重复仍存在，下一轮功能又会重新失控；
- 结论：不推荐作为主方案，只能用于修复明显违和点。

#### 方案 B：先收敛工作区骨架，再建立组件系统（推荐）

做法：

1. 将第一屏收敛为“文件树辅助 + AI 对话主栏 + 原型预览主舞台”；
2. 块编辑器和检查器通过模式切换、Inspector 或独占视图进入，不再默认成为同权重栏；
3. 建立有限的布局、表面、字体、控件和状态组件；
4. 再逐屏迁移，不做一次性大重写。

- 优点：符合产品方向，能从根上统一视觉；
- 缺点：需要调整第一屏信息架构；
- 结论：推荐。

#### 方案 C：重写整个工作区 Shell

做法：一次性替换所有栏位和界面组件。

- 优点：设计自由度最大；
- 缺点：会同时触碰布局持久化、编辑器、预览、AI 和窄窗行为，回归风险高；
- 结论：当前工作区已有大量未提交改动，不适合立即采用。

### 5.2 推荐的第一屏结构

桌面窗口：

```text
┌────────────┬──────────────────┬──────────────────────────────┐
│ 文件/页面树 │ AI 设计对话       │ Liquid Glass 原型预览          │
│ 200–240pt  │ 320–380pt        │ 自适应主舞台                    │
│            │ 提案与修改记录     │ 设备切换 / 选择 / Inspector     │
└────────────┴──────────────────┴──────────────────────────────┘
```

建议：

- 页面树可折叠；
- 块内容编辑通过页面模式或独占编辑打开，不长期占据第四栏；
- Inspector 作为预览右侧抽屉或 overlay，不再挤压主舞台；
- 高频动作保留在 toolbar，导出/代码生成/模板等低频动作进入菜单；
- 窄窗下只显示 AI 或预览之一，用 segmented control 切换，文件树进入侧栏。

### 5.3 最小设计令牌

不要继续无限增加数值，先约束到以下集合：

- 间距：4 / 8 / 12 / 16 / 24；
- 圆角：8（小控件）、12（卡片）、18（主 Glass 面板）；
- 控件高度：24 / 28 / 32；
- 表面：window / sidebar / content / canvas / elevated / selected；
- 字体角色：paneTitle / sectionTitle / body / caption / code；
- 描边：separator / focused / selected / destructive。

### 5.4 必须抽出的组件

- `WorkspacePane`
- `PaneHeader`
- `PaneToolbar`
- `InspectorSection`
- `StatusBanner`
- `EmptyState`
- `ChangeSetCardShell`
- `ComposerSurface`
- `MetadataRow`

迁移顺序建议：工作区 Shell → AI 面板 → 预览与 Inspector → 编辑器 → 搜索/菜单/数据库。

## 六、JSON 解析不准确的根因

### 6.1 上游 Schema 过松

`propose_design_document` 当前只严格要求：

- `pageID`
- `document`
- `document` 的少量顶层字段
- `root` 是一个 object

但没有完整描述：

- `DesignNode` 的必填字段；
- `type` 枚举；
- `children` 递归结构；
- 数字字段类型与范围；
- text/instance 的条件必填；
- token、component、variant 与 responsive 的结构；
- `additionalProperties: false`。

同时 `document` 还允许是转义后的 JSON 字符串，这会主动增加双重转义和截断概率。

**结论：** 模型并没有收到足够强的机器可执行契约，错误主要在解析前就已经产生。

### 6.2 模型被要求生成不适合它直接维护的数据

当前模型需要生成：

- 每个节点的 UUID；
- schemaVersion；
- componentID / variantID 引用；
- 大量绝对坐标；
- 完整递归文档；
- 可能达到 6–12 KB 的单次流式 tool arguments。

这会导致：

- UUID 格式错误或重复；
- 引用错位；
- 大 JSON 在流式输出中截断；
- 对象/数组括号错位；
- 节点字段遗漏；
- 不同 OpenAI 兼容 Provider 输出方言不一致。

### 6.3 下游修复器改变语义

现有修复器会执行：

- 自动补全被截断的括号；
- 取“可平衡的 JSON 前缀”；
- 移动孤立属性；
- 为脱离对象的数组补 frame wrapper；
- 将非 UUID 文本哈希为 UUID；
- 重复 ID 自动改成另一个 UUID；
- 缺少 x/y 时补 0；
- 缺少 width/height 时补 390×844；
- 缺少 children 时补空数组；
- 根据形状猜测并改写节点 type；
- 将无法解析的 instance 降级为 frame/rect；
- 将四角圆角数组压成一个最大值。

这些规则有恢复价值，但不能静默地被当作“准确解析”。例如：

- 补 390×844 可能把小元素变成整屏遮挡层；
- 截取平衡前缀可能丢掉后半段节点；
- `instance` 降级后丢失组件语义；
- 四角圆角压成最大值改变视觉；
- 重复 ID 修复后，原引用到底指向哪个节点并不确定。

### 6.4 当前测试更多验证“能过”，较少验证“没变”

现有测试已经积累约 90 KB 的真实 JSON 样本和 19 个修复/fixture 检查，这是很有价值的基础。

但多数断言关注：

- 可以 decode；
- 可以 validate；
- root 不为空；
- 某段文字还存在；
- 某个圆角被压成预期单值。

仍缺少：

- 修复前后节点数量与层级是否保留；
- 每个关键节点的几何、文字、颜色是否保留；
- 被丢弃字段和自动补值的明细；
- 生成结果的渲染快照；
- 不同 Provider 的成功率、修复率和拒绝率；
- 修复置信度与用户可见告警。

## 七、推荐的 JSON 架构

### 7.1 三种方案

#### 方案 A：补全现有 DesignDocument JSON Schema

- 优点：改动最小，可快速减少部分坏输出；
- 缺点：完整递归 Schema 很大，模型仍需生成 UUID 和完整文档；
- 适用：短期止血。

#### 方案 B：AI 输出紧凑 Design IR，客户端编译为 DesignDocument（推荐）

AI 输出使用人类可读 key，不直接生成 UUID 和持久化 schema：

```json
{
  "pageID": "...",
  "name": "Landing",
  "viewport": { "width": 390, "height": 844 },
  "nodes": [
    {
      "key": "hero",
      "kind": "frame",
      "layout": { "x": 0, "y": 0, "width": 390, "height": 240 },
      "style": { "fill": "#F5F5F7" },
      "children": ["title"]
    },
    {
      "key": "title",
      "kind": "text",
      "text": "Hello",
      "layout": { "x": 24, "y": 48, "width": 342, "height": 44 }
    }
  ]
}
```

客户端编译器负责：

- 分配 UUID；
- 解析 key 引用；
- 应用默认值；
- 校验范围；
- 输出明确 diagnostics；
- 最终生成可持久化 `DesignDocument`。

这样可以把“模型生成格式”和“本地存储格式”解耦。

#### 方案 C：默认使用 HTML，JSON 只作为高级模式

- 优点：视觉生成自由、短期成功率高；
- 缺点：失去结构化检查器、组件、token、响应式与本地编辑能力；
- 结论：可以作为显式 fallback，但不应成为默认主路径。

### 7.2 推荐的解析状态

所有提案应明确处于以下状态之一：

- `strict`：完全符合 Schema，未修复；
- `normalized`：只做无歧义标准化，例如数字字符串转 Double；
- `recovered`：发生结构修复，必须显示修复报告；
- `rejected`：截断、引用歧义或丢失过多，不生成可应用提案。

不能再用单一的“decode 成功”覆盖全部情况。

### 7.3 修复策略边界

可以自动执行：

- 去 BOM/NUL；
- 去末尾逗号；
- 数字字符串转数字；
- 合法非 UUID key 到 UUID 的确定性编译；
- 同义枚举映射，但记录 warning。

必须告警：

- 自动补字段；
- 自动改节点 type；
- instance 降级；
- 非对称圆角降级；
- 使用默认几何。

必须拒绝并重试：

- JSON 截断；
- 丢失大段 children；
- 重复 key 或引用歧义；
- 自动平衡后仍存在孤立属性；
- 修复会丢弃非空尾部内容。

### 7.4 Provider 兼容策略

“OpenAI compatible”不能假定所有 Provider 行为一致。建议增加能力层：

- 是否支持严格 tools Schema；
- 是否支持并行 tool calls；
- 是否稳定返回 tool call index；
- 是否支持 usage in stream；
- 推荐的最大 tool arguments 大小；
- 是否需要非流式 tool completion。

普通文本可以继续流式；大型结构化提案应允许按 Provider 切换为非流式严格 tool call，或使用更紧凑的 IR。

## 八、分阶段开发计划

### P0：稳定性止血

目标：恢复可运行、可验证的工作区。

状态：**已完成（2026-07-26）**

- [x] 修复 `BlockTextInput` / selection 发布循环；
- [x] 给状态更新增加相等值保护和程序性更新屏蔽；
- [x] 将失败 tool arguments 落盘改为显式 opt-in；
- [x] 给 JSON 修复路径记录所采用的 repair stage；
- [x] 建立打开参考项目的 CPU/响应性 smoke check；
- [x] 清理当前构建中的 main actor 警告。

完成标准：

- `swift build` 无新增警告；
- `swift run NotionDIYModelChecks` 通过；
- 参考项目打开后 3 秒内可交互、空闲 CPU < 10%；
- 桌面与窄窗均可完成基本输入。

### P1：统一第一屏与设计系统

目标：让用户一眼知道“在这里和 AI 讨论，在那里看原型”。

状态：**Partial（2026-07-26）**

- [x] 确定三段式第一屏；
- [x] 抽取最小令牌与共享组件；
- [x] 合并三类 ChangeSet 卡片壳层；
- [x] 收起低频 toolbar 动作；
- [x] Inspector 改抽屉/overlay；
- [x] 完成 AI、Preview、Editor 三个核心表面的迁移；
- [x] 建立桌面/紧凑/深色/浅色视觉清单；
- [ ] 完成视觉矩阵：960×692 Light/Dark 已通过，1440×900 Light/Dark 待复验；
- [x] 修复桌面侧栏被等分和窗口缩放污染栏宽偏好的问题；
- [ ] 完成 Page / Design JSON / HTML 三类 proposal 运行时状态验收；
- [ ] 实际触发 HTML、评审包、SwiftUI、React、JSON + HTML 五类导出；
- [ ] 完成块拖放的可观察重排验收。

完成标准：

- 第一屏不再默认出现四个同权重栏；
- 业务层不再新增硬编码颜色；
- 新界面间距、圆角和字体只使用令牌；
- 1440×900 与约 900×700 两种尺寸通过人工验收。

逐项结果与已提交截图见 [P1 工作区视觉与行为验收清单](2026-07-26-p1-visual-checklist.md)。

### P2：JSON 契约与编译管线

目标：从“尽量修到能解码”升级为“可解释、可度量、可拒绝”。

状态：**Complete（2026-07-28）**

- [x] 将 `propose_design_document` 新工具契约切换为 Design IR v1，不再要求模型生成节点 UUID 或持久化 `schemaVersion`；
- [x] 由客户端编译器完成 key 引用解析、范围/图校验和 `DesignDocument schemaVersion 12` 输出；
- [x] 使用 `pageID + 对象类型 + key` 作为稳定命名输入生成确定性 UUID；
- [x] 将旧 `{pageID, document}` 和完整嵌套 `document` 字符串限制在安全兼容边界；
- [x] 引入 strict / normalized / recovered / rejected 四态 outcome、diagnostics 和本地指标；
- [x] 截断、平衡前缀、重复引用歧义、猜测层级/几何、节点类型改变和 instance 降级不再进入可应用结果；
- [x] 为 `design-ir-strict.json` 与 `deepseek-design-args-repaired.json` 增加 golden semantic snapshot；
- [x] token 绑定按 IR key 校验并编译为持久化 token name；重复 key 和未知 number/color 引用直接拒绝；
- [x] typed Design IR 解码失败始终生成稳定的 `schema.decodeFailure` 路径诊断，不再出现 rejected 但错误数为 0；
- [x] recovered 卡片显示修复计数、展开明细和“确认修复并应用”；
- [x] rejected 卡片不显示应用按钮，只提供“重新生成结构化设计”“改用 HTML 预览”和忽略；
- [x] 删除自动 HTML fallback 状态；普通结构化请求不再暴露 HTML 工具；
- [x] HTML 仅在用户明确要求、当前页面已经是 HTML、双格式比较或 rejected 卡片显式回退时开放；
- [x] `swift build` 与 `swift run NotionDIYModelChecks` 通过；
- [x] 在 1440×900 与 900×700 下完成四态卡片、诊断展开、键盘焦点和旧 block/HTML 卡片布局的人工验收；
- [x] 为共用卡片壳动作显式启用 macOS 键盘焦点，实际 Tab 链覆盖新旧卡片的全部披露和动作控件。

本轮 fixture 实测结果：

| 状态 | 数量 | 比例 |
|---|---:|---:|
| strict | 2 | 13.3% |
| normalized | 1 | 6.7% |
| recovered | 1 | 6.7% |
| rejected | 11 | 73.3% |
| 合计 | 15 | 100% |

Golden semantic snapshot：

- `Tests/NotionDIYModelChecks/Fixtures/Snapshots/design-ir-strict.semantic.json`
- `Tests/NotionDIYModelChecks/Fixtures/Snapshots/deepseek-design-args-repaired.semantic.json`

视觉验收证据保存在未提交的 `.tmp/p2-visual-checks/`：

- `desktop-1440x900-collapsed.png`
- `desktop-1440x900-expanded.png`
- `narrow-900x700-collapsed.png`
- `narrow-900x700-expanded.png`
- `narrow-900x700-keyboard-focus.png`

桌面与窄窗均确认 diagnostics 不发生横向裁切；recovered 使用“确认修复并应用”；
rejected 只显示重试、HTML 和忽略；旧 block/HTML 卡片保留应用与忽略布局。键盘焦点
实测覆盖控件编号 `9/10、16/17/18、24/25/26、30/31/32/33、39/40、43/44`。

完成标准：

- [x] 严格样本直接通过，不进入 repair；
- [x] 真实样本有明确的成功率、标准化率、恢复率和拒绝率；
- [x] recovered 提案可查看修改明细，并要求明确确认；
- [x] 截断 JSON 不再静默补全后直接可应用；
- [x] 关键 fixture 的节点树、文字、几何、样式和引用语义快照稳定；
- [x] HTML fallback 只能由用户主动选择；
- [x] 桌面与窄窗四态提案卡片人工验收通过。

### P3：发布质量

目标：从开发原型进入可分发预览版。

- 性能与内存基线；
- 键盘导航、VoiceOver 和焦点顺序；
- 项目打开/保存/损坏恢复 UI；
- UI 自动化 smoke；
- 导入导出回归；
- Developer ID、公证和版本升级策略。

## 九、建议暂缓

在 P0–P2 完成前，建议暂缓：

- 新数据库属性；
- 新导出格式；
- 更复杂的多人/云能力；
- 在线市场；
- 更多局部 JSON repair 正则；
- 新的独立卡片样式；
- 对当前四栏结构继续做大规模视觉润色。

## 十、验证记录

最新一轮 P0/P1/P2 验证已执行：

```text
swift build
结果：通过
备注：仓库自身的 WorkspaceScrollView / DesignTreeEditing 警告已清理；
      当前 CLT 路径仍有链接器 search path 提示，属于本机工具链环境。

swift run NotionDIYModelChecks
结果：Model checks passed
P2 fixture 统计：strict=2 normalized=1 recovered=1 rejected=11 total=15

Scripts/check-app-launch.sh
结果：通过，NotionDIY 窗口可见且处于前台
```

视觉/运行检查：

- 空项目状态可启动；
- P0 历史复验：参考项目打开后 4 秒 CPU 为 0.2%；
- P1 最新复验：参考项目可交互后等待 4 秒，进程 CPU 为 0.0%；
- 修复版 1405×768 桌面补充证据中 Page Tree/AI 为 `236/372`，Preview 占剩余空间；该结果不能替代 1440×900 目标尺寸复验；
- 960×692 紧凑窗在 AI/Preview 单窗格间切换，文件树和工具抽屉不长期挤压主舞台；
- 紧凑 Light/Dark 两行通过；桌面 Light/Dark 已操作模式、抽屉和专注，但因尺寸不足保留为 Partial；
- 鼠标、键盘和 AX 三种分隔线调整均落盘，系统窗口缩放不再污染栏宽；
- 临时项目副本已验证输入、选区、粗体/斜体/代码、页面提及、撤销和重做；
- 未设置 `NOTIONDIY_DUMP_TOOL_ARGS=1` 时，不会落盘失败的 AI 参数。
- P2 四态卡片在 1440×900 与 900×700 下通过折叠/展开检查，长诊断可换行；
- P2 rejected 仅有重试、HTML 和忽略，recovered 使用确认式应用文案；
- P2 新旧提案卡片的 disclosure 与全部动作均进入 macOS 全键盘 Tab 焦点链。

偏好隔离事故：测试可能将真实 `city.skyz.NotionDIY` 域的 7 个 v1 布局键写为 `pageTreeVisible/editorVisible/previewVisible/aiVisible=1`、`pageTreeWidth=236`、`aiWidth=372`、`exclusivePane=preview`。写入前原值未捕获，因此没有猜测恢复或删除；发现后所有验证均改用唯一 bundle 域。

P1 仍为 Partial：桌面 1440×900 Light/Dark、AI proposal 三类运行时状态、实际导出触发和块拖放未验证。

P2 自动化、应用启动、桌面/窄窗视觉和键盘焦点验收均已通过。实际键盘检查发现共用卡片动作未显式进入全键盘焦点链，已由 `67fd016` 修复并复验。最终启动门禁还发现裸 SwiftPM 进程在 activation policy 已是 `.regular` 时会提前跳过置前动作，已由 `fe7fc20` 恢复为窗口挂载后异步激活，`Scripts/check-app-launch.sh` 从失败转为通过。

最终独立代码复审另发现 3 个重要问题，均已按先失败、后修复的聚焦检查收口：

- `b9ee8b6`：修复 IR token key 与持久化 token name 的绑定错位，并拒绝重复/未知 token 引用；
- `947a1e5`：为顶层和嵌套 typed decode 失败补齐稳定 JSONPath diagnostics；
- `5237b6f`：集中管理 AI 设计请求模式，普通结构化请求不再暴露或提示 HTML 工具。

二次复审继续验证边界，`c1ca995` 完成以下收口：

- HTML 意图覆盖常见中英文表达并优先识别否定；现有 HTML 页面也尊重“不使用 HTML”；
- 入站 tool call 再次按当前请求模式校验，兼容服务返回未声明工具时不会生成提案；
- token name 首尾空白会标准化并显示 diagnostic，持久化引用与 resolver 保持一致；
- `nan`、`inf`、`1e309` 等非有限数字字符串在 IR、legacy 和旧 repair 数值入口均不转换，
  避免 `JSONSerialization` 触发不可捕获异常；
- system prompt 按同一请求策略生成，并加入包含/排除关键工具的回归检查。

最终复核提交 `e89d31b` 覆盖更多 HTML 否定表达；混合响应中的未声明工具不再在合法
提案旁产生假失败。同时 rejected outcome 会完整保留 normalization/recovery/error
diagnostics，使可见明细与三类计数一致；legacy 与旧 repair 入口也补有非有限数字检查。
`0c4cd33` 随后将 HTML 意图收敛为逐分句、按最后一条明确指令决策，避免对文案/动画的
否定误伤后续 HTML 请求，也支持 macOS 智能弯引号。`0a01472` 补齐 ASCII 句号分句与
“避免使用 / 无需使用 / 不想用 HTML”等中文否定动作。

自由文本意图识别已有聚焦回归矩阵，但不应无限扩张为自然语言解析器；若后续需要更多
格式控制，优先在 composer 增加明确的“可编辑 Design IR / HTML 预览 / 双格式比较”
选择，而不是继续追加散落短语。

Mimo CLI 的整分支复审没有执行：该操作会把仓库代码发送到外部服务，未获得安全授权；
上述最终复审改由内部 Codex 子智能体只读完成。

## 十一、建议的下一步决策

P0 与 P2 已完成，P1 工作区统一主体已落地但验收状态为 Partial。建议下一步：

1. 完成 P2 最终分支审查并集成；
2. 收尾 P1 的 proposal、导出触发和块拖放三项验收债务；
3. P1 验收完成后进入 P3 发布质量。

继续增加局部 parser 修复不再是推荐路线；后续解析能力应以 IR 版本、编译器校验和可解释 diagnostics 演进。
