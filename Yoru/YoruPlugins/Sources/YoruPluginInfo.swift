import Foundation

public enum YoruPluginPermission: String, CaseIterable {
    case messages
    case send
    case network
}

public struct YoruPluginInfo: Equatable {
    public let id: String
    public let name: String
    public let version: String
    public let author: String
    public let about: String
    public let permissions: Set<YoruPluginPermission>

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

public struct YoruPluginMessage {
    public let id: Int32
    public let dialogId: Int64
    public let authorId: Int64
    public let authorName: String
    public let text: String
    public let isOutgoing: Bool

    public init(id: Int32, dialogId: Int64, authorId: Int64, authorName: String, text: String, isOutgoing: Bool) {
        self.id = id
        self.dialogId = dialogId
        self.authorId = authorId
        self.authorName = authorName
        self.text = text
        self.isOutgoing = isOutgoing
    }
}
