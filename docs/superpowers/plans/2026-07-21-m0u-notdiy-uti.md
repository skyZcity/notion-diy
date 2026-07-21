# M0-U `.notdiy` UTI — 实施计划

1. `Support/AppBundle/Info.plist`：导出 UTI + Document Type（package）
2. AppDelegate / `onOpenURL` → `AppWorkspaceModel.openProjects(fromExternalURLs:)`
3. checks + README

```bash
swift build && swift run NotionDIYModelChecks
Scripts/check-app-bundle.sh
```
