import NotionDIYCore
import SwiftUI

/// Focused actions so app-level commands can create pages while a project is open.
struct PageTreeCommandActions {
    var createSibling: () -> Void
    var createChild: () -> Void
    var beginRename: () -> Void
    var trashSelection: () -> Void
}

private struct PageTreeCommandActionsKey: FocusedValueKey {
    typealias Value = PageTreeCommandActions
}

extension FocusedValues {
    var pageTreeCommands: PageTreeCommandActions? {
        get { self[PageTreeCommandActionsKey.self] }
        set { self[PageTreeCommandActionsKey.self] = newValue }
    }
}

@MainActor
private final class PageTreePaneModel: ObservableObject {
    @Published var isTrashExpanded = true
    @Published var isPluginsExpanded = false
    @Published var renameTargetID: UUID?
    @Published var renameDraft = ""
    @Published var isRenamePresented = false
    @Published var templateSourcePageID: UUID?
    @Published var templateDraftName = ""
    @Published var isSaveTemplatePresented = false
    @Published var isSavingDatabaseTemplate = false
    @Published var templatePackMessage: String?
    @Published var isTemplatePackAlertPresented = false
}

struct PageTreePane: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @Environment(\.workspaceDrawerProvidesSurface) private var workspaceDrawerProvidesSurface
    @StateObject private var ui = PageTreePaneModel()

    private var activeRoots: [PageTreeNode] {
        PageTreeNode.activeRoots(from: store.session.state)
    }

    private var trashRoots: [PageTreeNode] {
        PageTreeNode.trashRoots(from: store.session.state)
    }

    private var selectionBinding: Binding<UUID?> {
        Binding(
            get: { store.selectedPageID },
            set: { store.selectPage($0) }
        )
    }

    private var trashExpandedBinding: Binding<Bool> {
        Binding(
            get: { ui.isTrashExpanded },
            set: { ui.isTrashExpanded = $0 }
        )
    }

    private var pluginsExpandedBinding: Binding<Bool> {
        Binding(
            get: { ui.isPluginsExpanded },
            set: { ui.isPluginsExpanded = $0 }
        )
    }

    private var renamePresentedBinding: Binding<Bool> {
        Binding(
            get: { ui.isRenamePresented },
            set: { ui.isRenamePresented = $0 }
        )
    }

    private var renameDraftBinding: Binding<String> {
        Binding(
            get: { ui.renameDraft },
            set: { ui.renameDraft = $0 }
        )
    }

    private var saveTemplatePresentedBinding: Binding<Bool> {
        Binding(
            get: { ui.isSaveTemplatePresented },
            set: { ui.isSaveTemplatePresented = $0 }
        )
    }

    private var templateDraftBinding: Binding<String> {
        Binding(
            get: { ui.templateDraftName },
            set: { ui.templateDraftName = $0 }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            pageList
        }
        .background(
            workspaceDrawerProvidesSurface
                ? Color.clear
                : WorkspaceChrome.Surface.sidebar
        )
        .focusedSceneValue(
            \.pageTreeCommands,
            PageTreeCommandActions(
                createSibling: { store.createSiblingPage() },
                createChild: { store.createChildPage() },
                beginRename: beginRenameSelection,
                trashSelection: trashSelection
            )
        )
        .alert("重命名页面", isPresented: renamePresentedBinding) {
            TextField("页面标题", text: renameDraftBinding)
            Button("取消", role: .cancel) {
                ui.renameTargetID = nil
            }
            Button("存储") {
                commitRename()
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("输入新的页面标题。")
        }
        .alert("另存为模板", isPresented: saveTemplatePresentedBinding) {
            TextField("模板名称", text: templateDraftBinding)
            Button("取消", role: .cancel) {
                ui.templateSourcePageID = nil
            }
            Button("存储") {
                commitSaveTemplate()
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text(ui.isSavingDatabaseTemplate ? "将保存数据库结构（不含行）。" : "将保存当前页面的块内容。")
        }
        .alert(
            "模板包",
            isPresented: Binding(
                get: { ui.isTemplatePackAlertPresented },
                set: { ui.isTemplatePackAlertPresented = $0 }
            )
        ) {
            Button("好", role: .cancel) {
                ui.templatePackMessage = nil
            }
        } message: {
            Text(ui.templatePackMessage ?? "")
        }
        .onKeyPress(.return) {
            guard ui.renameTargetID == nil else { return .ignored }
            beginRenameSelection()
            return .handled
        }
        .onKeyPress(.delete) {
            trashSelection()
            return .handled
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("页面")
                .font(.headline)
            Spacer(minLength: 0)
            Button {
                store.openPageOverview()
            } label: {
                Image(systemName: "square.grid.2x2")
            }
            .buttonStyle(.borderless)
            .help("\(L10n.tr("design.overview.open")) (⇧⌘O)")
            .accessibilityLabel(L10n.tr("design.overview.open"))

            Button {
                store.createSiblingPage()
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("\(L10n.tr("menu.newSiblingPage")) (⇧⌘N)")
            .accessibilityLabel(L10n.tr("menu.newSiblingPage"))

            Button {
                store.createChildPage()
            } label: {
                Image(systemName: "plus.square.on.square")
            }
            .buttonStyle(.borderless)
            .help("\(L10n.tr("menu.newChildPage")) (⌥⌘N)")
            .accessibilityLabel(L10n.tr("menu.newChildPage"))

            Button {
                store.createDatabasePage()
            } label: {
                Image(systemName: "tablecells.badge.ellipsis")
            }
            .buttonStyle(.borderless)
            .help("新建数据库")
            .accessibilityLabel("新建数据库")

            Menu {
                if store.sortedTemplates.isEmpty {
                    Text("暂无模板")
                } else {
                    ForEach(store.sortedTemplates) { template in
                        Button(template.name) {
                            store.createFromTemplate(templateID: template.id)
                        }
                    }
                }
                Divider()
                Button("导出全部模板…") {
                    exportAllTemplates()
                }
                .disabled(store.sortedTemplates.isEmpty)
                Button("导入模板包…") {
                    importTemplatePack()
                }
            } label: {
                Image(systemName: "doc.badge.plus")
            }
            .menuStyle(.borderlessButton)
            .help("从模板新建 / 导入导出")
            .accessibilityLabel("模板")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var pageList: some View {
        List(selection: selectionBinding) {
            OutlineGroup(activeRoots, children: \.children) { node in
                activeRow(node)
                    .tag(node.id)
            }

            Section {
                DisclosureGroup(isExpanded: trashExpandedBinding) {
                    if trashRoots.isEmpty {
                        Text("回收站为空")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        OutlineGroup(trashRoots, children: \.children) { node in
                            trashRow(node)
                                .tag(node.id)
                        }
                    }
                } label: {
                    Label("回收站", systemImage: "trash")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                DisclosureGroup(isExpanded: pluginsExpandedBinding) {
                    if store.sortedPlugins.isEmpty {
                        Text("暂无插件。可在项目包 plugins/ 目录添加清单 JSON。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.sortedPlugins) { plugin in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(plugin.name)
                                        .font(.caption.weight(.medium))
                                    Spacer(minLength: 0)
                                    Text("v\(plugin.version)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                if let description = plugin.description, !description.isEmpty {
                                    Text(description)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                if plugin.capabilities.isEmpty {
                                    Text("无能力声明")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.tertiary)
                                } else {
                                    Text(plugin.capabilities.joined(separator: ", "))
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(3)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } label: {
                    Label("插件（\(store.sortedPlugins.count)）", systemImage: "puzzlepiece.extension")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .listStyle(.sidebar)
        .workspaceScrollbarsStyled()
    }

    @ViewBuilder
    private func activeRow(_ node: PageTreeNode) -> some View {
        HStack(spacing: 6) {
            Image(systemName: node.isDatabase ? "tablecells" : "doc.text")
                .foregroundStyle(.secondary)
            Text(node.title)
                .lineLimit(1)
            if node.hasIssue {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help("此页面存在问题")
                    .accessibilityLabel("问题页面")
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button("新建子页面") {
                store.selectPage(node.id)
                store.createChildPage()
            }
            Button("新建数据库") {
                store.createDatabasePage(parentID: node.id)
            }
            Button("重命名…") {
                presentRename(for: node.id, title: node.title)
            }
            Button("另存为模板…") {
                presentSaveTemplate(for: node.id, title: node.title, isDatabase: node.isDatabase)
            }
            Divider()
            Button("上移") { moveUp(node.id) }
            Button("下移") { moveDown(node.id) }
            Button("升级（减少缩进）") { outdent(node.id) }
            Button("降级（增加缩进）") { indent(node.id) }
            Divider()
            Button("移入回收站", role: .destructive) {
                store.trashPage(id: node.id)
            }
        }
    }

    @ViewBuilder
    private func trashRow(_ node: PageTreeNode) -> some View {
        HStack(spacing: 6) {
            Image(systemName: node.isDatabase ? "tablecells" : "doc.text")
                .foregroundStyle(.secondary)
            Text(node.title)
                .lineLimit(1)
                .foregroundStyle(.secondary)
            if node.hasIssue {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("问题页面")
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button("恢复") {
                store.restorePage(id: node.id)
            }
        }
    }

    private func beginRenameSelection() {
        guard let id = store.selectedPageID,
              let page = store.session.state.manifest.pages.first(where: { $0.id == id })
        else {
            return
        }
        presentRename(for: id, title: page.title)
    }

    private func presentRename(for id: UUID, title: String) {
        ui.renameTargetID = id
        ui.renameDraft = title
        ui.isRenamePresented = true
    }

    private func presentSaveTemplate(for id: UUID, title: String, isDatabase: Bool) {
        ui.templateSourcePageID = id
        ui.templateDraftName = title
        ui.isSavingDatabaseTemplate = isDatabase
        ui.isSaveTemplatePresented = true
    }

    private func commitRename() {
        guard let id = ui.renameTargetID else { return }
        store.renamePage(id: id, newTitle: ui.renameDraft)
        ui.renameTargetID = nil
    }

    private func commitSaveTemplate() {
        guard let id = ui.templateSourcePageID else { return }
        if ui.isSavingDatabaseTemplate {
            store.saveDatabaseAsTemplate(pageID: id, name: ui.templateDraftName)
        } else {
            store.savePageAsTemplate(pageID: id, name: ui.templateDraftName)
        }
        ui.templateSourcePageID = nil
    }

    private func exportAllTemplates() {
        let defaultName = store.projectTitle
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty ? "templates" : "\(store.projectTitle)-templates"
        switch ProjectFilePanels.pickTemplatePackExportLocation(defaultName: defaultName) {
        case .failure(.cancelled):
            return
        case .failure:
            presentTemplatePackMessage("无法选择导出位置。")
        case .success(let url):
            switch store.exportAllTemplates(to: url, packName: defaultName) {
            case .success(let count):
                presentTemplatePackMessage("已导出 \(count) 个模板。")
            case .failure(let error):
                presentTemplatePackMessage("导出失败：\(String(describing: error))")
            }
        }
    }

    private func importTemplatePack() {
        switch ProjectFilePanels.pickTemplatePackImport() {
        case .failure(.cancelled):
            return
        case .failure:
            presentTemplatePackMessage("无法选择模板包。")
        case .success(let url):
            switch store.importTemplates(from: url) {
            case .success(let count):
                presentTemplatePackMessage("已导入 \(count) 个模板。")
            case .failure(let error):
                presentTemplatePackMessage("导入失败：\(String(describing: error))")
            }
        }
    }

    private func presentTemplatePackMessage(_ message: String) {
        ui.templatePackMessage = message
        ui.isTemplatePackAlertPresented = true
    }

    private func trashSelection() {
        guard let id = store.selectedPageID,
              store.session.state.manifest.pages.contains(where: { $0.id == id })
        else {
            return
        }
        store.trashPage(id: id)
    }

    private func moveUp(_ id: UUID) {
        guard let page = activePage(id),
              let index = siblingIndex(of: page),
              index > 0
        else {
            return
        }
        store.movePage(id: id, newParentID: page.parentID, newPosition: index - 1)
    }

    private func moveDown(_ id: UUID) {
        guard let page = activePage(id) else { return }
        let siblings = activeSiblings(of: page)
        guard let index = siblings.firstIndex(where: { $0.id == id }),
              index < siblings.count - 1
        else {
            return
        }
        store.movePage(id: id, newParentID: page.parentID, newPosition: index + 1)
    }

    private func indent(_ id: UUID) {
        guard let page = activePage(id) else { return }
        let siblings = activeSiblings(of: page)
        guard let index = siblings.firstIndex(where: { $0.id == id }), index > 0 else { return }
        let newParent = siblings[index - 1]
        let childCount = store.session.state.manifest.pages.filter { $0.parentID == newParent.id }.count
        store.expandedPageIDs.insert(newParent.id)
        store.movePage(id: id, newParentID: newParent.id, newPosition: childCount)
    }

    private func outdent(_ id: UUID) {
        guard let page = activePage(id),
              let parentID = page.parentID,
              let parent = activePage(parentID)
        else {
            return
        }
        let parentSiblings = store.session.state.manifest.pages
            .filter { $0.parentID == parent.parentID }
            .sorted(by: Self.pageSort)
        guard let parentIndex = parentSiblings.firstIndex(where: { $0.id == parentID }) else { return }
        store.movePage(id: id, newParentID: parent.parentID, newPosition: parentIndex + 1)
    }

    private func activePage(_ id: UUID) -> PageRecord? {
        store.session.state.manifest.pages.first(where: { $0.id == id })
    }

    private func activeSiblings(of page: PageRecord) -> [PageRecord] {
        store.session.state.manifest.pages
            .filter { $0.parentID == page.parentID }
            .sorted(by: Self.pageSort)
    }

    private func siblingIndex(of page: PageRecord) -> Int? {
        activeSiblings(of: page).firstIndex(where: { $0.id == page.id })
    }

    private static func pageSort(_ lhs: PageRecord, _ rhs: PageRecord) -> Bool {
        if lhs.position != rhs.position {
            return lhs.position < rhs.position
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
