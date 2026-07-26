import AppKit
import SwiftUI

enum WorkspaceChrome {
    static let compactBreakpoint: CGFloat = 1100
    static let aiDrawerWidth: CGFloat = 340
    static let previewUtilityWidth: CGFloat = 312

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
    }

    enum Radius {
        static let control: CGFloat = 8
        static let card: CGFloat = 12
        static let panel: CGFloat = 18
    }

    enum ControlHeight {
        static let compact: CGFloat = 24
        static let regular: CGFloat = 28
        static let prominent: CGFloat = 32
    }

    enum Surface {
        static var window: Color { Color(nsColor: .windowBackgroundColor) }
        static var sidebar: Color { Color(nsColor: .controlBackgroundColor) }
        static var content: Color { Color(nsColor: .textBackgroundColor) }
        static var canvas: Color { Color(nsColor: .underPageBackgroundColor) }
        static var elevated: Color { Color(nsColor: .windowBackgroundColor) }
        static var selected: Color { Color.accentColor.opacity(Opacity.selected) }
    }

    enum Typography {
        static let paneTitle = Font.headline
        static let sectionTitle = Font.subheadline.weight(.semibold)
        static let body = Font.body
        static let caption = Font.caption
        static let code = Font.system(.body, design: .monospaced)
    }

    enum Stroke {
        static var separator: Color { Color(nsColor: .separatorColor) }
        static var focused: Color { Color.accentColor }
        static var selected: Color { Color.accentColor.opacity(Opacity.selectedStroke) }
    }

    enum Status {
        static var success: Color { Color(nsColor: .systemGreen) }
        static var warning: Color { Color(nsColor: .systemOrange) }
        static var destructive: Color { Color(nsColor: .systemRed) }
    }

    enum Opacity {
        static let subtle: Double = 0.06
        static let selected: Double = 0.10
        static let tint: Double = 0.12
        static let selectedStroke: Double = 0.35
        static let emphasized: Double = 0.90
        static let shadow: Double = 0.28
    }

    enum StrokeWidth {
        static let hairline: CGFloat = 1
    }

    enum Shadow {
        static var color: Color {
            Color(nsColor: .shadowColor).opacity(Opacity.shadow)
        }
        static let radius: CGFloat = Radius.control
        static let offset: CGFloat = Spacing.xxs
    }

    // Compatibility aliases for surfaces that have not migrated to nested tokens yet.
    static let spacingXS: CGFloat = Spacing.xs
    static let spacingS: CGFloat = Spacing.sm
    static let spacingM: CGFloat = Spacing.md
    static var windowBackground: Color { Surface.window }
    static var sidebarBackground: Color { Surface.sidebar }
    static var contentBackground: Color { Surface.content }
    static var canvasBackground: Color { Surface.canvas }
    static var separator: Color { Stroke.separator }
    static var rowSelected: Color { Surface.selected }
    static var rowSelectedStroke: Color { Stroke.selected }
    static var secondaryFill: Color { Color.primary.opacity(Opacity.subtle) }
    static var error: Color { Status.destructive }
}
