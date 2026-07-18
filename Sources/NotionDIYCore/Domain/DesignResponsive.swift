import Foundation

public struct DesignLayoutOverride: Equatable, Sendable, Codable {
    public var x: Double?
    public var y: Double?
    public var width: Double?
    public var height: Double?
    public var fontSize: Double?
    /// When true, the node is omitted from the presentation tree for that device.
    public var hidden: Bool?

    public init(
        x: Double? = nil,
        y: Double? = nil,
        width: Double? = nil,
        height: Double? = nil,
        fontSize: Double? = nil,
        hidden: Bool? = nil
    ) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.fontSize = fontSize
        self.hidden = hidden
    }
}

public struct DesignResponsiveOverrides: Equatable, Sendable, Codable {
    public var phone: DesignLayoutOverride?
    public var tablet: DesignLayoutOverride?
    public var desktop: DesignLayoutOverride?

    public init(
        phone: DesignLayoutOverride? = nil,
        tablet: DesignLayoutOverride? = nil,
        desktop: DesignLayoutOverride? = nil
    ) {
        self.phone = phone
        self.tablet = tablet
        self.desktop = desktop
    }

    public func override(for device: DesignPreviewDevice) -> DesignLayoutOverride? {
        switch device {
        case .phone: return phone
        case .tablet: return tablet
        case .desktop: return desktop
        }
    }
}

public enum DesignResponsiveResolver {
    public static func resolvedDocument(
        _ document: DesignDocument,
        device: DesignPreviewDevice
    ) -> DesignDocument {
        var copy = document
        if let root = apply(node: document.root, device: device) {
            copy.root = root
        } else {
            // Root must remain a frame; if somehow hidden, keep original.
            copy.root = document.root
        }
        return copy
    }

    private static func apply(node: DesignNode, device: DesignPreviewDevice) -> DesignNode? {
        if let override = node.responsive?.override(for: device), override.hidden == true {
            return nil
        }

        var next = node
        if let override = node.responsive?.override(for: device) {
            if let x = override.x {
                next.x = x
                next.xToken = nil
            }
            if let y = override.y {
                next.y = y
                next.yToken = nil
            }
            if let width = override.width {
                next.width = width
                next.widthToken = nil
            }
            if let height = override.height {
                next.height = height
                next.heightToken = nil
            }
            if let fontSize = override.fontSize {
                next.fontSize = fontSize
                next.fontSizeToken = nil
            }
        }
        next.children = node.children.compactMap { apply(node: $0, device: device) }
        return next
    }
}
