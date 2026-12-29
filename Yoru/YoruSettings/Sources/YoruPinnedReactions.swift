import Foundation

public let yoruStreamerModeDidChangeNotification = Notification.Name("YoruStreamerModeDidChange")

public final class YoruPinnedReactions: @unchecked Sendable {
    public static let shared = YoruPinnedReactions()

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

    public func setText(_ text: String, isChannel: Bool) {
        self.store.setString(text, self.key(isChannel))
    }

    public func emojis(isChannel: Bool) -> [String] {
        var result: [String] = []
        for character in self.store.string(self.key(isChannel)) {
            let value = String(character)
            let isEmoji = character.unicodeScalars.contains(where: { $0.properties.isEmoji && $0.value > 0xff })
            if isEmoji && !result.contains(value) {
                result.append(value)
            }
        }
        return result
    }

    public func active(isChannel: Bool) -> [String] {
        let flag: YoruFlag = isChannel ? .pinnedReactionsInChannels : .pinnedReactionsInChats
        return flag.isOn ? self.emojis(isChannel: isChannel) : []
    }
}
