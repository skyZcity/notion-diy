# M0-R 本地 .app 打包 — 实施计划

1. `Support/AppBundle/Info.plist`（bundle id / 版本 / 最低系统）
2. `Scripts/package-app.sh`：`swift build` → 组装 `dist/NotionDIY.app`
3. `Scripts/check-app-bundle.sh`：结构与 plist 校验
4. README + roadmap

```bash
swift build && swift run NotionDIYModelChecks
Scripts/check-app-bundle.sh
```
