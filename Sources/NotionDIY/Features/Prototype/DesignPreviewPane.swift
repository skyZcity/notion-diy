import AppKit
import NotionDIYCore
import SwiftUI

@MainActor
private final class PreviewDeviceState: ObservableObject {
    @Published var previewDevice: DesignPreviewDevice = .phone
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
}
