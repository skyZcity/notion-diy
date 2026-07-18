import CoreGraphics
import Foundation

public enum DesignPreviewDevice: String, CaseIterable, Codable, Equatable, Sendable {
    case phone
    case tablet
    case desktop

    public var size: CGSize {
        switch self {
        case .phone: return CGSize(width: 390, height: 844)
        case .tablet: return CGSize(width: 768, height: 1024)
        case .desktop: return CGSize(width: 1280, height: 800)
        }
    }
}

public enum DesignPreviewFit {
    public static func scale(
        contentWidth: Double,
        contentHeight: Double,
        viewportWidth: Double,
        viewportHeight: Double
    ) -> Double {
        guard contentWidth > 0, contentHeight > 0,
              viewportWidth > 0, viewportHeight > 0
        else {
            return 1
        }
        return min(viewportWidth / contentWidth, viewportHeight / contentHeight)
    }
}
