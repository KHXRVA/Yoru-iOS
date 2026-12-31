import Foundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import EntityKeyboard

public final class YoruPinnedReactionsMode {
    let title: String
    let switchTitle: String
    let switchInfo: String
    let info: String
    let save: (Bool, [MessageReaction.Reaction]) -> Void

    public init(title: String, switchTitle: String, switchInfo: String, info: String, save: @escaping (Bool, [MessageReaction.Reaction]) -> Void) {
        self.title = title
        self.switchTitle = switchTitle
        self.switchInfo = switchInfo
        self.info = info
        self.save = save
    }
}

public func yoruPinnedReactionsScreen(context: AccountContext, isOn: Bool, reactions: [MessageReaction.Reaction], mode: YoruPinnedReactionsMode) -> Signal<ViewController, NoError> {
    return context.engine.stickers.availableReactions()
    |> mapToSignal { availableReactions -> Signal<AvailableReactions, NoError> in
        if let availableReactions {
            return .single(availableReactions)
        }
        return .complete()
    }
    |> take(1)
    |> mapToSignal { availableReactions -> Signal<ViewController, NoError> in
        let fileIds = reactions.compactMap { reaction -> Int64? in
            if case let .custom(fileId) = reaction {
                return fileId
            }
            return nil
        }
        return context.engine.stickers.resolveInlineStickers(fileIds: fileIds)
        |> take(1)
        |> deliverOnMainQueue
        |> map { files -> ViewController in
            let items = reactions.compactMap { reaction -> EmojiComponentReactionItem? in
                switch reaction {
                case let .custom(fileId):
                    return files[fileId].flatMap { EmojiComponentReactionItem(reaction: reaction, file: TelegramMediaFile.Accessor($0)) }
                case let .builtin(value):
                    let plain = yoruPlainEmoji(value)
                    for item in availableReactions.reactions {
                        if case let .builtin(other) = item.value, yoruPlainEmoji(other) == plain {
                            return EmojiComponentReactionItem(reaction: item.value, file: item.selectAnimation)
                        }
                    }
                    return nil
                case .stars:
                    return nil
                }
            }
            let content = PeerAllowedReactionsScreen.Content(isEnabled: isOn, enabledReactions: items, availableReactions: availableReactions, reactionSettings: nil, isStarReactionAvailable: false)
            return PeerAllowedReactionsScreen(context: context, peerId: context.account.peerId, initialContent: content, yoru: mode)
        }
    }
}

private func yoruPlainEmoji(_ value: String) -> String {
    return value.replacingOccurrences(of: "\u{fe0f}", with: "")
}
