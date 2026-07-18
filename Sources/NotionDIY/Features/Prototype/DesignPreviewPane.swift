import AppKit
import NotionDIYCore
import SwiftUI

@MainActor
private final class PreviewDeviceState: ObservableObject {
    @Published var previewDevice: DesignPreviewDevice = .phone
    @Published var isAddTokenPresented = false
    @Published var tokenNameDraft = ""
    @Published var tokenColorDraft = "#2563EB"
    @Published var isAddNumberTokenPresented = false
    @Published var numberTokenNameDraft = ""
    @Published var numberTokenValueDraft = "16"
}

struct DesignPreviewPane: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @ObservedObject var chatStore: AIChatStore
    @StateObject private var previewDeviceState = PreviewDeviceState()

    private var previewDevice: DesignPreviewDevice {
        previewDeviceState.previewDevice
    }

    private var activeProposal: DesignChangeSet? {
        chatStore.activeDesignProposalForSelectedPage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            previewToolbar

            GlassPanel {
                previewContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .alert(
            "添加颜色令牌",
            isPresented: Binding(
                get: { previewDeviceState.isAddTokenPresented },
                set: { previewDeviceState.isAddTokenPresented = $0 }
            )
        ) {
            TextField(
                "名称（如 accent）",
                text: Binding(
                    get: { previewDeviceState.tokenNameDraft },
                    set: { previewDeviceState.tokenNameDraft = $0 }
                )
            )
            TextField(
                "颜色（#RRGGBB）",
                text: Binding(
                    get: { previewDeviceState.tokenColorDraft },
                    set: { previewDeviceState.tokenColorDraft = $0 }
                )
            )
            Button("取消", role: .cancel) {}
            Button("添加") {
                store.upsertDesignToken(
                    name: previewDeviceState.tokenNameDraft,
                    color: previewDeviceState.tokenColorDraft
                )
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("节点 fill 可写 $名称 引用此令牌。")
        }
        .alert(
            "添加数字令牌",
            isPresented: Binding(
                get: { previewDeviceState.isAddNumberTokenPresented },
                set: { previewDeviceState.isAddNumberTokenPresented = $0 }
            )
        ) {
            TextField(
                "名称（如 space.md）",
                text: Binding(
                    get: { previewDeviceState.numberTokenNameDraft },
                    set: { previewDeviceState.numberTokenNameDraft = $0 }
                )
            )
            TextField(
                "数值",
                text: Binding(
                    get: { previewDeviceState.numberTokenValueDraft },
                    set: { previewDeviceState.numberTokenValueDraft = $0 }
                )
            )
            Button("取消", role: .cancel) {}
            Button("添加") {
                let raw = previewDeviceState.numberTokenValueDraft
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let value = Double(raw) {
                    store.upsertDesignNumberToken(
                        name: previewDeviceState.numberTokenNameDraft,
                        value: value
                    )
                }
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("节点可用 widthToken 等字段写 $名称 引用。")
        }
    }

    private var previewToolbar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(activeProposal != nil ? L10n.tr("design.pendingTitle") : L10n.tr("design.title"))
                    .font(.title2.weight(.semibold))
                Text(L10n.tr("design.subtitle"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if showsDevicePicker {
                Picker("", selection: $previewDeviceState.previewDevice) {
                    ForEach(DesignPreviewDevice.allCases, id: \.self) { device in
                        Text(deviceTitle(device)).tag(device)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 280)
            }

            if canExportDesign {
                Button(L10n.tr("design.export.button")) {
                    exportDesignHTML()
                }
                Button(L10n.tr("design.reviewExport.button")) {
                    exportDesignReviewPack()
                }
            }

            Spacer()
        }
    }

    private var showsDevicePicker: Bool {
        store.selectedPageID != nil
            && (activeProposal != nil || store.designForSelectedPage() != nil)
            && store.selectedPageDesignIssue == nil
    }

    private var canExportDesign: Bool {
        store.selectedPageID != nil
            && store.designForSelectedPage() != nil
            && store.selectedPageDesignIssue == nil
    }

    @ViewBuilder
    private var previewContent: some View {
        if store.selectedPageID == nil {
            selectPageState
        } else if let proposal = activeProposal {
            comparisonState(proposal: proposal)
        } else if let issue = store.selectedPageDesignIssue {
            errorState(issue)
        } else if let design = store.designForSelectedPage() {
            designState(design)
        } else {
            emptyState
        }
    }

    private func comparisonState(proposal: DesignChangeSet) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                currentPane
                proposalPane(proposal.document)
            }
            VStack(spacing: 12) {
                currentPane
                proposalPane(proposal.document)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
    }

    @ViewBuilder
    private var currentPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("design.current"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            if let issue = store.selectedPageDesignIssue {
                pendingCurrentIssueState(issue)
            } else if let design = store.designForSelectedPage() {
                deviceChrome {
                    DesignWebView(
                        design: design,
                        device: previewDevice,
                        onOpenPage: { store.selectPage($0) }
                    )
                }
            } else {
                pendingCurrentEmptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func proposalPane(_ document: DesignDocument) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("design.proposal"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            deviceChrome {
                DesignWebView(
                    design: document,
                    device: previewDevice,
                    onOpenPage: { store.selectPage($0) }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var selectPageState: some View {
        VStack(spacing: 12) {
            Image(systemName: "sidebar.left")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(L10n.tr("design.selectPage"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(L10n.tr("design.empty"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(L10n.tr("design.createSample")) {
                store.createSampleDesignForSelectedPage()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private var pendingCurrentEmptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(L10n.tr("design.empty"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pendingCurrentIssueState(_ issue: ProjectIssue) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text(L10n.tr("design.error", designIssueMessage(issue)))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func designState(_ design: DesignDocument) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(design.name)
                .font(.headline)

            tokensSection(design)
            numberTokensSection(design)
            componentsSection(design)

            deviceChrome {
                DesignWebView(
                    design: design,
                    device: previewDevice,
                    onOpenPage: { store.selectPage($0) }
                )
            }
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
    }

    @ViewBuilder
    private func tokensSection(_ design: DesignDocument) -> some View {
        DisclosureGroup {
            if design.tokens.isEmpty {
                Text("暂无令牌。可用 $accent 等形式引用颜色。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(design.tokens) { token in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(tokenSwatchColor(token.color))
                            .frame(width: 14, height: 14)
                        Text("$\(token.name)")
                            .font(.caption.monospaced())
                        Text(token.color)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button(role: .destructive) {
                            store.deleteDesignToken(tokenID: token.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("删除令牌")
                    }
                }
            }
            Button("添加颜色令牌…") {
                previewDeviceState.tokenNameDraft = ""
                previewDeviceState.tokenColorDraft = "#2563EB"
                previewDeviceState.isAddTokenPresented = true
            }
            .buttonStyle(.borderless)
            .font(.caption)
        } label: {
            Text("设计令牌（\(design.tokens.count)）")
                .font(.subheadline.weight(.medium))
        }
    }

    @ViewBuilder
    private func numberTokensSection(_ design: DesignDocument) -> some View {
        DisclosureGroup {
            if design.numberTokens.isEmpty {
                Text("暂无数字令牌。可用 $space.md 等形式引用尺寸。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(design.numberTokens) { token in
                    HStack(spacing: 8) {
                        Text("$\(token.name)")
                            .font(.caption.monospaced())
                        Text(token.value.formatted())
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button(role: .destructive) {
                            store.deleteDesignNumberToken(tokenID: token.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("删除数字令牌")
                    }
                }
            }
            Button("添加数字令牌…") {
                previewDeviceState.numberTokenNameDraft = ""
                previewDeviceState.numberTokenValueDraft = "16"
                previewDeviceState.isAddNumberTokenPresented = true
            }
            .buttonStyle(.borderless)
            .font(.caption)
        } label: {
            Text("数字令牌（\(design.numberTokens.count)）")
                .font(.subheadline.weight(.medium))
        }
    }

    @ViewBuilder
    private func componentsSection(_ design: DesignDocument) -> some View {
        DisclosureGroup {
            if design.components.isEmpty {
                Text("暂无组件。可添加 PrimaryButton 示例，再插入实例。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(design.components) { component in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.on.square")
                                .font(.caption)
                            Text(component.name)
                                .font(.caption.monospaced())
                            if !component.variants.isEmpty {
                                Text("+\(component.variants.count)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Menu {
                                Button("默认") {
                                    store.insertDesignComponentInstance(componentID: component.id)
                                }
                                ForEach(component.variants) { variant in
                                    Button(variant.name) {
                                        store.insertDesignComponentInstance(
                                            componentID: component.id,
                                            variantID: variant.id
                                        )
                                    }
                                }
                            } label: {
                                Text("插入")
                            }
                            .menuStyle(.borderlessButton)
                            .help("在画布根下插入实例或变体")
                            Button(role: .destructive) {
                                store.deleteDesignComponent(componentID: component.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("删除组件定义")
                        }
                        ForEach(component.variants) { variant in
                            Text("· \(variant.name)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 22)
                        }
                    }
                }
            }
            Button("添加 PrimaryButton 示例组件") {
                store.ensureSamplePrimaryButtonComponent()
            }
            .buttonStyle(.borderless)
            .font(.caption)
        } label: {
            Text("设计组件（\(design.components.count)）")
                .font(.subheadline.weight(.medium))
        }
    }

    private func deviceChrome<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let size = previewDevice.size
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr(
                "design.device.frameLabel",
                deviceTitle(previewDevice),
                Int(size.width),
                Int(size.height)
            ))
            .font(.caption)
            .foregroundStyle(.secondary)

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.15))
                )
        }
    }

    private func deviceTitle(_ device: DesignPreviewDevice) -> String {
        switch device {
        case .phone:
            return L10n.tr("design.device.phone")
        case .tablet:
            return L10n.tr("design.device.tablet")
        case .desktop:
            return L10n.tr("design.device.desktop")
        }
    }

    private func errorState(_ issue: ProjectIssue) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text(L10n.tr("design.error", designIssueMessage(issue)))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(L10n.tr("design.createSample")) {
                store.createSampleDesignForSelectedPage()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private func designIssueMessage(_ issue: ProjectIssue) -> String {
        switch issue {
        case .missingDocument:
            return L10n.tr("design.error.missingDocument")
        case .decodeFailed(let message):
            return message
        case .validationFailed(let error):
            return String(describing: error)
        }
    }

    private func exportDesignReviewPack() {
        guard let startPageID = store.selectedPageID,
              let pages = store.reachableDesignExportPages()
        else { return }

        guard let rendererJS = DesignWebView.loadRendererJavaScript() else {
            presentExportError(L10n.tr("design.export.error.rendererMissing"))
            return
        }

        let defaultName = reviewPackDefaultName()
        let title = reviewPackTitle()

        switch ProjectFilePanels.pickReviewPackExportLocation(defaultName: defaultName) {
        case .failure(.cancelled):
            return
        case .success(let packageURL):
            do {
                try DesignReviewExporter.export(
                    title: title,
                    startPageID: startPageID,
                    pages: pages,
                    device: previewDevice,
                    toPackageDirectory: packageURL,
                    rendererJavaScript: rendererJS
                )
                let indexURL = packageURL.appendingPathComponent("index.html")
                NSWorkspace.shared.activateFileViewerSelecting([indexURL])
            } catch let error as DesignReviewExportError {
                presentExportError(reviewExportErrorMessage(error))
            } catch {
                presentExportError(String(describing: error))
            }
        case .failure:
            return
        }
    }

    private func reviewPackDefaultName() -> String {
        let pageTitle = store.selectedPageTitle ?? "design-review"
        let sanitized = pageTitle
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        return sanitized.isEmpty ? "design-review" : sanitized
    }

    private func reviewPackTitle() -> String {
        let project = store.projectTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let page = store.selectedPageTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if project.isEmpty {
            return page.isEmpty ? "Design Review" : page
        }
        if page.isEmpty || page == project {
            return project
        }
        return "\(project) — \(page)"
    }

    private func reviewExportErrorMessage(_ error: DesignReviewExportError) -> String {
        switch error {
        case .outputExists:
            return L10n.tr("design.reviewExport.error.outputExists")
        case .encodingFailed:
            return L10n.tr("design.export.error.encodingFailed")
        case .writeFailed:
            return L10n.tr("design.export.error.writeFailed")
        }
    }

    private func exportDesignHTML() {
        guard let startPageID = store.selectedPageID,
              let pages = store.reachableDesignExportPages()
        else { return }

        guard let rendererJS = DesignWebView.loadRendererJavaScript() else {
            presentExportError(L10n.tr("design.export.error.rendererMissing"))
            return
        }

        switch ProjectFilePanels.pickExportDirectory() {
        case .failure(.cancelled):
            return
        case .success(let directory):
            do {
                try DesignHTMLExporter.exportSite(
                    startPageID: startPageID,
                    pages: pages,
                    device: previewDevice,
                    toDirectory: directory,
                    rendererJavaScript: rendererJS
                )
                let indexURL = directory.appendingPathComponent("index.html")
                NSWorkspace.shared.activateFileViewerSelecting([indexURL])
            } catch let error as DesignHTMLExportError {
                presentExportError(exportErrorMessage(error))
            } catch {
                presentExportError(String(describing: error))
            }
        case .failure:
            return
        }
    }

    private func exportErrorMessage(_ error: DesignHTMLExportError) -> String {
        switch error {
        case .directoryMissing:
            return L10n.tr("design.export.error.directoryMissing")
        case .outputExists:
            return L10n.tr("design.export.error.outputExists")
        case .encodingFailed:
            return L10n.tr("design.export.error.encodingFailed")
        case .writeFailed:
            return L10n.tr("design.export.error.writeFailed")
        }
    }

    private func presentExportError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = L10n.tr("design.export.error.title")
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func tokenSwatchColor(_ hex: String) -> Color {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        guard value.count == 6, let int = UInt64(value, radix: 16) else {
            return Color.gray.opacity(0.3)
        }
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        return Color(red: r, green: g, blue: b)
    }
}
