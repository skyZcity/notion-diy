import SwiftUI

private struct WorkspaceDrawerProvidesSurfaceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var workspaceDrawerProvidesSurface: Bool {
        get { self[WorkspaceDrawerProvidesSurfaceKey.self] }
        set { self[WorkspaceDrawerProvidesSurfaceKey.self] = newValue }
    }
}

enum WorkspacePaneSurface {
    case sidebar
    case content
    case canvas
}

struct WorkspacePane<Content: View>: View {
    let surface: WorkspacePaneSurface
    let content: Content

    init(surface: WorkspacePaneSurface, @ViewBuilder content: () -> Content) {
        self.surface = surface
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(surfaceColor)
    }

    private var surfaceColor: Color {
        switch surface {
        case .sidebar:
            WorkspaceChrome.Surface.sidebar
        case .content:
            WorkspaceChrome.Surface.content
        case .canvas:
            WorkspaceChrome.Surface.canvas
        }
    }
}

struct PaneHeader<Actions: View>: View {
    let title: String
    let subtitle: String?
    let actions: Actions

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.subtitle = subtitle
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: WorkspaceChrome.Spacing.sm) {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xxs) {
                Text(title)
                    .font(WorkspaceChrome.Typography.paneTitle)
                    .lineLimit(1)

                if let subtitle {
                    Text(subtitle)
                        .font(WorkspaceChrome.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: WorkspaceChrome.Spacing.sm)
            actions
        }
        .padding(.horizontal, WorkspaceChrome.Spacing.md)
        .padding(.vertical, WorkspaceChrome.Spacing.sm)
        .overlay(alignment: .bottom) {
            Divider()
                .overlay(WorkspaceChrome.Stroke.separator)
        }
    }
}

struct PaneToolbar<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        HStack(spacing: WorkspaceChrome.Spacing.xs) {
            content
        }
        .frame(minHeight: WorkspaceChrome.ControlHeight.regular)
        .padding(.horizontal, WorkspaceChrome.Spacing.md)
        .padding(.vertical, WorkspaceChrome.Spacing.xs)
        .overlay(alignment: .bottom) {
            Divider()
                .overlay(WorkspaceChrome.Stroke.separator)
        }
    }
}

struct WorkspaceOverlayDrawer<Content: View>: View {
    let edge: Edge
    let width: CGFloat
    let onClose: () -> Void
    let content: Content

    init(
        edge: Edge,
        width: CGFloat,
        onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.edge = edge
        self.width = width
        self.onClose = onClose
        self.content = content()
    }

    var body: some View {
        content
            .environment(\.workspaceDrawerProvidesSurface, true)
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .background(drawerBackground)
            .overlay(alignment: separatorAlignment) {
                separator
            }
            .shadow(
                color: WorkspaceChrome.Shadow.color,
                radius: WorkspaceChrome.Shadow.radius,
                x: shadowOffset.width,
                y: shadowOffset.height
            )
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: drawerAlignment
            )
            .onExitCommand(perform: onClose)
    }

    @ViewBuilder
    private var drawerBackground: some View {
        if #available(macOS 15.0, *) {
            Rectangle().fill(.regularMaterial)
        } else {
            Rectangle().fill(WorkspaceChrome.Surface.elevated)
        }
    }

    @ViewBuilder
    private var separator: some View {
        switch edge {
        case .leading, .trailing:
            Rectangle()
                .fill(WorkspaceChrome.Stroke.separator)
                .frame(width: WorkspaceChrome.StrokeWidth.hairline)
        case .top, .bottom:
            Rectangle()
                .fill(WorkspaceChrome.Stroke.separator)
                .frame(height: WorkspaceChrome.StrokeWidth.hairline)
        }
    }

    private var drawerAlignment: Alignment {
        switch edge {
        case .top:
            .top
        case .leading:
            .leading
        case .bottom:
            .bottom
        case .trailing:
            .trailing
        }
    }

    private var separatorAlignment: Alignment {
        switch edge {
        case .top:
            .bottom
        case .leading:
            .trailing
        case .bottom:
            .top
        case .trailing:
            .leading
        }
    }

    private var shadowOffset: CGSize {
        switch edge {
        case .top:
            CGSize(width: .zero, height: WorkspaceChrome.Shadow.offset)
        case .leading:
            CGSize(width: WorkspaceChrome.Shadow.offset, height: .zero)
        case .bottom:
            CGSize(width: .zero, height: -WorkspaceChrome.Shadow.offset)
        case .trailing:
            CGSize(width: -WorkspaceChrome.Shadow.offset, height: .zero)
        }
    }
}

enum WorkspaceStatusTone {
    case info
    case success
    case warning
    case destructive
}

struct StatusBanner: View {
    let message: String
    let tone: WorkspaceStatusTone

    var body: some View {
        HStack(spacing: WorkspaceChrome.Spacing.xs) {
            Image(systemName: iconName)
            Text(message)
                .font(WorkspaceChrome.Typography.body)
        }
        .foregroundStyle(toneColor)
        .padding(WorkspaceChrome.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            toneColor.opacity(WorkspaceChrome.Opacity.tint),
            in: RoundedRectangle(
                cornerRadius: WorkspaceChrome.Radius.control,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: WorkspaceChrome.Radius.control,
                style: .continuous
            )
            .strokeBorder(
                toneColor.opacity(WorkspaceChrome.Opacity.selectedStroke),
                lineWidth: WorkspaceChrome.StrokeWidth.hairline
            )
        }
    }

    private var toneColor: Color {
        switch tone {
        case .info:
            WorkspaceChrome.Stroke.focused
        case .success:
            WorkspaceChrome.Status.success
        case .warning:
            WorkspaceChrome.Status.warning
        case .destructive:
            WorkspaceChrome.Status.destructive
        }
    }

    private var iconName: String {
        switch tone {
        case .info:
            "info.circle"
        case .success:
            "checkmark.circle"
        case .warning:
            "exclamationmark.triangle"
        case .destructive:
            "xmark.octagon"
        }
    }
}

struct InspectorSection<Content: View>: View {
    let title: String
    @Binding var isExpanded: Bool
    let content: Content

    init(
        title: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        _isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            content
                .padding(.top, WorkspaceChrome.Spacing.xs)
        } label: {
            Text(title)
                .font(WorkspaceChrome.Typography.sectionTitle)
        }
        .padding(WorkspaceChrome.Spacing.md)
        .background(
            WorkspaceChrome.Surface.content,
            in: RoundedRectangle(
                cornerRadius: WorkspaceChrome.Radius.card,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: WorkspaceChrome.Radius.card,
                style: .continuous
            )
            .strokeBorder(
                WorkspaceChrome.Stroke.separator,
                lineWidth: WorkspaceChrome.StrokeWidth.hairline
            )
        }
    }
}

struct WorkspaceEmptyState: View {
    let systemImage: String
    let title: String
    let message: String?
    let actionTitle: String?
    let action: (() -> Void)?

    init(
        systemImage: String,
        title: String,
        message: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: WorkspaceChrome.Spacing.md) {
            Image(systemName: systemImage)
                .font(WorkspaceChrome.Typography.paneTitle)
                .foregroundStyle(.secondary)

            VStack(spacing: WorkspaceChrome.Spacing.xs) {
                Text(title)
                    .font(WorkspaceChrome.Typography.sectionTitle)

                if let message {
                    Text(message)
                        .font(WorkspaceChrome.Typography.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .controlSize(.regular)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(WorkspaceChrome.Spacing.lg)
    }
}

struct ComposerSurface<Content: View>: View {
    let isFocused: Bool
    let content: Content

    init(isFocused: Bool, @ViewBuilder content: () -> Content) {
        self.isFocused = isFocused
        self.content = content()
    }

    var body: some View {
        content
            .font(WorkspaceChrome.Typography.body)
            .padding(WorkspaceChrome.Spacing.sm)
            .background(composerBackground)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: WorkspaceChrome.Radius.card,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: WorkspaceChrome.Radius.card,
                    style: .continuous
                )
                .strokeBorder(
                    isFocused
                        ? WorkspaceChrome.Stroke.focused
                        : WorkspaceChrome.Stroke.separator,
                    lineWidth: WorkspaceChrome.StrokeWidth.hairline
                )
            }
    }

    @ViewBuilder
    private var composerBackground: some View {
        if #available(macOS 15.0, *) {
            Rectangle().fill(.regularMaterial)
        } else {
            Rectangle().fill(WorkspaceChrome.Surface.elevated)
        }
    }
}

struct MetadataRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: WorkspaceChrome.Spacing.md) {
            Text(label)
                .font(WorkspaceChrome.Typography.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: WorkspaceChrome.Spacing.md)

            Text(value)
                .font(WorkspaceChrome.Typography.body)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}
