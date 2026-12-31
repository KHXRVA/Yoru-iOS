import Foundation

public enum YoruPluginPermission: String, CaseIterable {
    case messages
    case send
    case network
}

private let yoruSimilarLetters: [Character: Character] = [
    "\u{0430}": "a", "\u{0435}": "e", "\u{043E}": "o", "\u{0440}": "p", "\u{0441}": "c", "\u{0443}": "y", "\u{0445}": "x",
    "\u{0455}": "s", "\u{0456}": "i", "\u{0501}": "d", "\u{051D}": "w", "\u{04BB}": "h", "\u{0433}": "r", "0": "o",
]

public struct YoruPluginInfo: Equatable {
    public let id: String
    public let name: String
    public let version: String
    public let author: String
    public let about: String
    public let permissions: Set<YoruPluginPermission>

    public var claimsYoru: Bool {
        let author = self.author.precomposedStringWithCompatibilityMapping.lowercased()
        let plain = String(author.filter { $0.isLetter || $0.isNumber }.map { yoruSimilarLetters[$0] ?? $0 })
        return plain == "yoru" || ["yorugram", "yoruhelp", "shxdw"].contains(where: { plain.contains($0) })
    }

    public init?(source: String) {
        var values: [String: String] = [:]
        for line in source.components(separatedBy: .newlines).prefix(40) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                continue
            }
            guard line.hasPrefix("//") else {
                break
            }
            let content = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
            guard content.hasPrefix("@"), let space = content.firstIndex(of: " ") else {
                continue
            }
            let key = String(content[content.index(after: content.startIndex) ..< space])
            values[key] = content[space...].trimmingCharacters(in: .whitespaces)
        }
        guard let id = values["id"], id.range(of: "^[a-z0-9_.-]{2,64}$", options: .regularExpression) != nil, let name = values["name"], !name.isEmpty else {
            return nil
        }
        self.id = id
        self.name = String(name.prefix(64))
        self.version = values["version"] ?? "1.0"
        self.author = values["author"] ?? ""
        self.about = values["description"] ?? ""
        self.permissions = Set((values["permissions"] ?? "").components(separatedBy: CharacterSet(charactersIn: ", ")).compactMap { YoruPluginPermission(rawValue: $0) })
    }
}

public struct YoruPluginSetting: Equatable {
    public enum Kind: String {
        case toggle = "switch"
        case text
        case choice
        case button
        case note
    }

    public let key: String
    public let kind: Kind
    public let title: String
    public let options: [String]
}

public struct YoruPluginMenuItem: Equatable {
    public let pluginId: String
    public let index: Int
    public let title: String
}
