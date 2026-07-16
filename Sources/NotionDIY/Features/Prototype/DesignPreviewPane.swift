import NotionDIYCore
import SwiftUI

struct DesignPreviewPane: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @ObservedObject var chatStore: AIChatStore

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

            Spacer()
        }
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
                DesignWebView(design: design)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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

            DesignWebView(design: document)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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

            DesignWebView(design: design)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
