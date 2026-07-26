import AppKit
import SwiftUI

enum WorkspaceChrome {
    static let compactBreakpoint: CGFloat = 1100
    static let aiDrawerWidth: CGFloat = 340
    static let previewUtilityWidth: CGFloat = 312

    static let spacingXS: CGFloat = 8
    static let spacingS: CGFloat = 12
    static let spacingM: CGFloat = 16

    static var windowBackground: Color { Color(nsColor: .windowBackgroundColor) }
    static var sidebarBackground: Color { Color(nsColor: .controlBackgroundColor) }
    static var contentBackground: Color { Color(nsColor: .textBackgroundColor) }
    static var canvasBackground: Color { Color(nsColor: .underPageBackgroundColor) }
    static var separator: Color { Color(nsColor: .separatorColor) }

    static var rowSelected: Color { Color.accentColor.opacity(0.10) }
    static var rowSelectedStroke: Color { Color.accentColor.opacity(0.35) }
    static var secondaryFill: Color { Color.primary.opacity(0.06) }
    static var error: Color { Color(nsColor: .systemRed) }
}
