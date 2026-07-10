import NotionDIYCore
import SwiftUI

struct ProjectWorkspaceView: View {
    @ObservedObject var appModel: AppWorkspaceModel

    var body: some View {
        Group {
            if let session = appModel.session {
                OpenedProjectWorkspaceView(session: session)
                    .id(session.packageURL)
            } else {
                EmptyProjectWorkspaceView(appModel: appModel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Opened project

private struct OpenedProjectWorkspaceView: View {
    @StateObject private var store: ProjectWorkspaceStore

    init(session: ProjectSession) {
        _store = StateObject(wrappedValue: ProjectWorkspaceStore(session: session))
    }

    var body: some View {
        VStack(spacing: 0) {
            workspaceHeader

            Divider()

            HStack(spacing: 0) {
                pageTreePlaceholder
                    .frame(width: 260)
                    .background(.bar)

                Divider()

                previewPlaceholder
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(18)
                    .background(workspaceBackground)

                Divider()

                aiPanelPlaceholder
                    .frame(width: 320)
                    .background(.bar)
            }
        }
    }

    private var workspaceHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(store.projectTitle)
                .font(.headline)
                .lineLimit(1)

            Text(saveStatusText)
                .font(.subheadline)
                .foregroundStyle(saveStatusColor)
                .lineLimit(1)

            Spacer(minLength: 8)

            if let pageTitle = store.selectedPageTitle {
                Text(pageTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var pageTreePlaceholder: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("页面")
                .font(.headline)
            Text("页面树将在后续任务接入。")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("当前选中：\(store.selectedPageTitle ?? "无")")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("页面树占位")
    }

    private var previewPlaceholder: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text("预览")
                    .font(.title3.weight(.semibold))
                Text("块结构预览将在后续任务接入。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("块预览占位")
    }

    private var aiPanelPlaceholder: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Label("AI Designer", systemImage: "sparkles")
                    .font(.title3.weight(.semibold))
                Text(aiContextHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)

            Divider()

            Text("AI 对话面板占位。后续可基于当前页面继续设计迭代。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(16)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("AI 面板占位")
    }

    private var aiContextHint: String {
        if let title = store.selectedPageTitle {
            return "当前页面：\(title)"
        }
        return "选择一个页面后，可在此描述设计意图。"
    }

    private var saveStatusText: String {
        switch store.saveStatus {
        case .saved:
            return "已保存"
        case .saving:
            return "保存中…"
        case .failed(let reason):
            return "保存失败：\(reason)"
        }
    }

    private var saveStatusColor: Color {
        switch store.saveStatus {
        case .saved:
            return .secondary
        case .saving:
            return .secondary
        case .failed:
            return .red
        }
    }

    @ViewBuilder
    private var workspaceBackground: some View {
        if #available(macOS 15.0, *) {
            Color(nsColor: .underPageBackgroundColor)
                .overlay(.thinMaterial.opacity(0.45))
        } else {
            Color(nsColor: .controlBackgroundColor)
        }
    }
}

// MARK: - Empty state

private struct EmptyProjectWorkspaceView: View {
    @ObservedObject var appModel: AppWorkspaceModel

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Text("NotionDIY")
                    .font(.largeTitle.weight(.semibold))
                Text("创建或打开本地 .notdiy 项目，开始页面与原型工作。")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 12) {
                Button("新建项目") {
                    appModel.createProject()
                }
                .keyboardShortcut("n")
                .buttonStyle(.borderedProminent)

                Button("打开项目") {
                    appModel.openProject()
                }
                .keyboardShortcut("o")
            }

            if !appModel.recentProjects.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("最近项目")
                        .font(.headline)

                    ForEach(appModel.recentProjects, id: \.path) { url in
                        Button {
                            Task {
                                await appModel.openProject(at: url)
                            }
                        } label: {
                            HStack {
                                Image(systemName: "folder")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(displayName(for: url))
                                        .font(.body.weight(.medium))
                                    Text(url.path)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(16)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if let error = appModel.lastErrorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: 480)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func displayName(for url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return name.isEmpty ? url.lastPathComponent : name
    }
}
