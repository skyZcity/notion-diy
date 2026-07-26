import Foundation

public struct DesignHTMLChangeSet: Equatable, Sendable, Codable {
    public var pageID: UUID
    public var name: String
    /// Full HTML document or a body fragment wrapped at preview time.
    public var html: String

    public init(pageID: UUID, name: String, html: String) {
        self.pageID = pageID
        self.name = name
        self.html = html
    }
}

public enum DesignHTMLChangeSetDecoding {
    public static func decode(fromArgumentsJSON json: String) throws -> DesignHTMLChangeSet {
        guard json.data(using: .utf8) != nil else {
            throw DesignChangeSetDecodeError.invalidArgumentsUTF8
        }
        guard let object = AIToolArgumentsJSONRepair.parseObject(json) else {
            throw DesignChangeSetDecodeError.invalidJSONObject(
                AIToolArgumentsJSONRepair.failureHint(json)
            )
        }

        guard let pageIDRaw = object["pageID"] as? String,
              let pageID = UUID(uuidString: pageIDRaw.trimmingCharacters(in: .whitespacesAndNewlines))
        else {
            throw DesignChangeSetDecodeError.decoding("Missing or invalid pageID.")
        }

        let name = (object["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = (name?.isEmpty == false) ? name! : "HTML Preview"

        guard let html = extractHTML(from: object), !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DesignChangeSetDecodeError.decoding("Missing or empty html field.")
        }

        return DesignHTMLChangeSet(pageID: pageID, name: resolvedName, html: html)
    }

    private static func extractHTML(from object: [String: Any]) -> String? {
        if let html = object["html"] as? String {
            return unwrapEmbeddedJSONString(html)
        }
        return nil
    }

    private static func unwrapEmbeddedJSONString(_ string: String) -> String {
        var current = string.trimmingCharacters(in: .whitespacesAndNewlines)
        for _ in 0 ..< 3 {
            guard current.hasPrefix("\"") || current.hasPrefix("{") || current.hasPrefix("<") else {
                break
            }
            if current.hasPrefix("<") {
                return current
            }
            guard let data = current.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data)
            else {
                break
            }
            if let nested = parsed as? String {
                current = nested
                continue
            }
            break
        }
        return current
    }
}
