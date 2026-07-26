# P1 工作区视觉与行为验收清单

验收日期：2026-07-26
验收基线：`fcd0de56135656452f43242115f5508d83707d1d`

## 视觉矩阵

| Size | Appearance | Prototype mode | Content mode | Drawers | Result |
|---|---|---|---|---|---|
| 1440×900（目标） | Light | File tree + AI + Preview | File tree + Editor | AI + Preview utility | Partial：本次仅取得 1405×768 补充证据；修复版 AX 为 Page Tree 236、AI 372，仍待目标尺寸复验 |
| 1440×900（目标） | Dark | File tree + AI + Preview | File tree + Editor | AI + Preview utility | Partial：本次深色 fallback 为 1404×768，已操作模式、抽屉和专注，仍待目标尺寸复验 |
| 960×692 | Light | AI/Preview single-pane | Editor | File tree + AI + Preview utility | Pass |
| 960×692 | Dark | AI/Preview single-pane | Editor | File tree + AI + Preview utility | Pass |

每一行只有在模式切换、紧凑窗格、文件树、AI 抽屉、Preview 工具抽屉、专注模式均已实际操作，并确认工具栏无裁剪、窗格无横向挤压后，才可改为 `Pass`。
当前矩阵结论为 **Partial**：两个紧凑行通过，两个桌面行缺少计划要求的 `1440×900` 实测。

## 桌面栏宽修复复验

- [x] 修复版桌面窗口显示 Page Tree `236`、AI `372`，Preview 保持为自适应主舞台。
- [x] 窗口在桌面/紧凑尺寸之间切换后，偏好仍为 `236/372`，系统窗口缩放不再回写栏宽。
- [x] AX `Increment` 将 Page Tree 从 `236` 调到 `246` 并落盘。
- [x] 键盘 `Right/Left` 将 AI 从 `372` 调到 `382` 再恢复 `372`。
- [x] 鼠标拖动将 Page Tree 从 `246` 调到约 `255.64`（AX 显示 `256`）并落盘。
- [ ] 退出后的偏好值仍为 Page Tree `255.640625`、AI `372`，且新进程正常空闲；Computer Use 无法重新取得该重启窗口，重启后的视觉值保留为工具限制下未复核。

## 行为验收

- [ ] AI proposal：页面 ChangeSet、Design JSON ChangeSet、HTML ChangeSet 的三类运行时状态未验证；参考项目没有可安全复现的离线 proposal 状态。
- [ ] Preview tools/exports：Inspector/Resources、非挤压抽屉和分组状态保留已验证；HTML、评审包、SwiftUI、React、JSON + HTML 五个菜单入口可见，但二级菜单自动化不稳定，未完成实际触发。
- [ ] Editor behavior：输入、选区、粗体、斜体、代码、页面提及、斜杠菜单、链接、撤销/重做、搜索和模式切换已验证；块拖放三次自动化均未产生可观察重排，保留为未验证。
- [x] Persistence migration：唯一验证域中的 v1 `pageTreeVisible/editorVisible/previewVisible/aiVisible/pageTreeWidth/aiWidth/exclusivePane` 迁移到 v2；二次启动保留用户改成的 Content mode。
- [x] Keyboard close：抽屉内部获得焦点后，`Esc` 关闭当前抽屉；AI 草稿和 Preview 工具分组在同一运行期内保留。
- [x] Idle CPU：参考项目可交互后等待 4 秒，`NotionDIY` 进程 CPU 为 0.0%。

## 自动门禁

- [x] `swift build`
- [x] `swift run NotionDIYModelChecks`
- [ ] `Scripts/check-app-launch.sh`（最终回归时 macOS 已锁定，脚本无法满足 visible/frontmost 条件；本轮较早时曾通过）
- [x] `git diff --check`

## 证据与备注

- [桌面浅色 1405×768 补充证据](assets/p1-workspace-validation/desktop-light-1405x768-fixed.jpg)。
- [桌面深色 1404×768 fallback 补充证据](assets/p1-workspace-validation/desktop-dark-1404x768-fallback.jpg)。
- [紧凑浅色 960×692 证据](assets/p1-workspace-validation/compact-light-960x692.jpg)。
- [紧凑深色 960×692 证据](assets/p1-workspace-validation/compact-dark-960x692.jpg)。
- 深色 fallback 通过系统设置 UI 临时切换，验收后已恢复浅色；全局 `AppleInterfaceStyle` key 再次确认为不存在。
- 最终启动门禁失败后，Computer Use 直接报告 Mac 已锁定；这是桌面环境阻塞，不记为产品通过，也不据此判断为代码回归。
- 偏好隔离事故：测试可能将真实 `city.skyz.NotionDIY` 域的 7 个 v1 布局键写为 `pageTreeVisible/editorVisible/previewVisible/aiVisible=1`、`pageTreeWidth=236`、`aiWidth=372`、`exclusivePane=preview`。写入前原值未捕获，因此没有猜测恢复或删除；发现后所有验证均改用唯一 bundle 域。
- 视觉矩阵本身仍为 Partial，且 AI proposal 运行时状态、实际导出触发和块拖放未验证，所以 P1 总体状态为 **Partial**，不得标记 Complete。
