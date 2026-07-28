import SwiftUI

enum ChangeSetCardVisualState {
    case pending
    case applied
    case dismissed
    case blocked
}

struct CardShellAction: Identifiable {
    let id: String
    let title: String
    let role: ButtonRole?
    let action: () -> Void
}

struct ChangeSetCardShell<Details: View>: View {
    let title: String
    let state: ChangeSetCardVisualState
    let canApply: Bool
    let applyTitle: String
    let dismissTitle: String
    let appliedTitle: String
    let dismissedTitle: String
    let blockedMessage: String
    let onApply: (() -> Void)?
    let onDismiss: () -> Void
    let secondaryActions: [CardShellAction]
    let details: Details

    /// Standard initializer used by block and HTML cards — Apply + Dismiss.
    init(
        title: String,
        state: ChangeSetCardVisualState,
        canApply: Bool,
        applyTitle: String,
        dismissTitle: String,
        appliedTitle: String,
        dismissedTitle: String,
        blockedMessage: String,
        onApply: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        @ViewBuilder details: () -> Details
    ) {
        self.title = title
        self.state = state
        self.canApply = canApply
        self.applyTitle = applyTitle
        self.dismissTitle = dismissTitle
        self.appliedTitle = appliedTitle
        self.dismissedTitle = dismissedTitle
        self.blockedMessage = blockedMessage
        self.onApply = onApply
        self.onDismiss = onDismiss
        self.secondaryActions = []
        self.details = details()
    }

    /// Extended initializer for design cards that may omit Apply and add secondary actions.
    init(
        title: String,
        state: ChangeSetCardVisualState,
        canApply: Bool,
        applyTitle: String,
        dismissTitle: String,
        appliedTitle: String,
        dismissedTitle: String,
        blockedMessage: String,
        onApply: (() -> Void)?,
        onDismiss: @escaping () -> Void,
        secondaryActions: [CardShellAction] = [],
        @ViewBuilder details: () -> Details
    ) {
        self.title = title
        self.state = state
        self.canApply = canApply
        self.applyTitle = applyTitle
        self.dismissTitle = dismissTitle
        self.appliedTitle = appliedTitle
        self.dismissedTitle = dismissedTitle
        self.blockedMessage = blockedMessage
        self.onApply = onApply
        self.onDismiss = onDismiss
        self.secondaryActions = secondaryActions
        self.details = details()
    }

    var body: some View {
        ChromeCard {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.sm) {
                Text(title)
                    .font(WorkspaceChrome.Typography.sectionTitle)

                details

                statusLabel

                if showsActions {
                    actionButtons

                    if !canApply, onApply != nil {
                        StatusBanner(message: blockedMessage, tone: .warning)
                    }
                }
            }
        }
        .frame(maxWidth: 260, alignment: .leading)
    }

    @ViewBuilder
    private var actionButtons: some View {
        if let onApply {
            HStack(spacing: WorkspaceChrome.Spacing.xs) {
                Button(applyTitle, action: onApply)
                    .buttonStyle(.borderedProminent)
                    .focusable()
                    .disabled(!canApply)

                Button(dismissTitle, action: onDismiss)
                    .buttonStyle(.bordered)
                    .focusable()
            }
        }
        if !secondaryActions.isEmpty {
            VStack(spacing: WorkspaceChrome.Spacing.xs) {
                ForEach(secondaryActions) { action in
                    Button(action.title, role: action.role, action: action.action)
                        .buttonStyle(.bordered)
                        .focusable()
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button(dismissTitle, action: onDismiss)
                    .buttonStyle(.bordered)
                    .focusable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var showsActions: Bool {
        state == .pending || state == .blocked
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch state {
        case .pending, .blocked:
            EmptyView()
        case .applied:
            Label(appliedTitle, systemImage: "checkmark.circle.fill")
                .font(WorkspaceChrome.Typography.caption.weight(.semibold))
                .foregroundStyle(WorkspaceChrome.Status.success)
        case .dismissed:
            Label(dismissedTitle, systemImage: "xmark.circle")
                .font(WorkspaceChrome.Typography.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}
