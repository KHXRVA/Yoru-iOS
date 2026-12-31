import Foundation

public let yoruStreamerModeDidChangeNotification = Notification.Name("YoruStreamerModeDidChange")

public enum YoruPinnedReaction: Equatable {
    case emoji(String)
    case custom(Int64)
}

public final class YoruPinnedReactions: @unchecked Sendable {
    public static let shared = YoruPinnedReactions()

    private static let customPrefix = "custom:"

    private let store = YoruSettingsStore.shared

    private init() {
        self.store.register(defaults: [
            self.key(false): "\u{1F44D}\u{2764}\u{1F525}",
            self.key(true): "\u{1F44D}\u{2764}\u{1F525}",
        ])
    }

    private func key(_ isChannel: Bool) -> String {
        return isChannel ? "yoru.pinnedReactions.channels" : "yoru.pinnedReactions.chats"
    }

    private func flag(_ isChannel: Bool) -> YoruFlag {
        return isChannel ? .pinnedReactionsInChannels : .pinnedReactionsInChats
    }

    public func setReactions(_ reactions: [YoruPinnedReaction], isChannel: Bool) {
        let tokens = reactions.map { reaction -> String in
            switch reaction {
            case let .emoji(value):
                return value
            case let .custom(id):
                return YoruPinnedReactions.customPrefix + "\(id)"
            }
        }
        self.store.setString(tokens.joined(separator: " "), self.key(isChannel))
    }

    public func reactions(isChannel: Bool) -> [YoruPinnedReaction] {
        var result: [YoruPinnedReaction] = []
        for token in self.store.string(self.key(isChannel)).split(separator: " ") {
            var found: [YoruPinnedReaction] = []
            if token.hasPrefix(YoruPinnedReactions.customPrefix) {
                if let id = Int64(token.dropFirst(YoruPinnedReactions.customPrefix.count)) {
                    found.append(.custom(id))
                }
            } else {
                for character in token where character.unicodeScalars.contains(where: { $0.properties.isEmoji && $0.value > 0xff }) {
                    found.append(.emoji(String(character)))
                }
            }
            for reaction in found where !result.contains(reaction) {
                result.append(reaction)
            }
        }
        return result
    }

    public func isOn(isChannel: Bool) -> Bool {
        return self.flag(isChannel).isOn
    }

    public func setOn(_ value: Bool, isChannel: Bool) {
        self.flag(isChannel).set(value)
    }

    public func active(isChannel: Bool) -> [YoruPinnedReaction] {
        return self.isOn(isChannel: isChannel) ? self.reactions(isChannel: isChannel) : []
    }
}
