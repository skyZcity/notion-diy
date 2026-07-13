import NotionDIYCore
import SwiftUI

struct DesignPreviewPane: View {
    @ObservedObject var store: ProjectWorkspaceStore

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
                Text(L10n.tr("design.title"))
                    .font(.title2.weight(.semibold))
                Text(L10n.tr("design.subtitle"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        if store.selectedPageID == nil {
            selectPageState
        } else if let issue = store.selectedPageDesignIssue {
            errorState(issue)
        } else if let design = store.designForSelectedPage() {
            designState(design)
        } else {
            emptyState
        }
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

    private func designState(_ design: DesignDocument) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(design.name)
                .font(.headline)
            Text(L10n.tr("design.previewPlaceholder"))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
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
}
