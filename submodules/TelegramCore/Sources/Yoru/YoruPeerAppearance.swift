import Foundation
import Postbox
import YoruSettings

public func yoruHidesPremiumStatuses() -> Bool {
    return YoruFlag.hidePremiumStatuses.isOn
}

public func yoruHidesReactions(inChatWith peer: Peer?) -> Bool {
    if let channel = peer as? TelegramChannel {
        if case .broadcast = channel.info {
            return YoruFlag.hideChannelReactions.isOn
        }
        return YoruFlag.hideGroupReactions.isOn
    } else if peer is TelegramGroup {
        return YoruFlag.hideGroupReactions.isOn
    } else if peer is TelegramUser || peer is TelegramSecretChat {
        return YoruFlag.hidePrivateReactions.isOn
    }
    return false
}

func yoruWithoutReplies(transaction: Transaction, messages: [(Bool, EnqueueMessage)]) -> [(Bool, EnqueueMessage)] {
    if !YoruFlag.hideReplyOnForward.isOn {
        return messages
    }
    return messages.map { transformed, message in
        guard case let .forward(source, threadId, _, attributes, correlationId) = message, let options = attributes.first(where: { $0 is ForwardOptionsMessageAttribute }) as? ForwardOptionsMessageAttribute, options.hideNames else {
            return (transformed, message)
        }
        guard let sourceMessage = transaction.getMessage(source), sourceMessage.attributes.contains(where: { $0 is ReplyMessageAttribute }), !sourceMessage.isCopyProtected(), sourceMessage.media.count <= 1 else {
            return (transformed, message)
        }
        let media = sourceMessage.media.first
        if let media, !(media is TelegramMediaImage || media is TelegramMediaFile || media is TelegramMediaWebpage) {
            return (transformed, message)
        }
        var updatedAttributes = attributes.filter { !($0 is ForwardOptionsMessageAttribute) }
        if !options.hideCaptions, let entities = sourceMessage.textEntitiesAttribute {
            updatedAttributes.append(entities)
        }
        let hasContentMedia = media is TelegramMediaImage || media is TelegramMediaFile
        let text = options.hideCaptions && hasContentMedia ? "" : sourceMessage.text
        let reference = media.flatMap { AnyMediaReference.message(message: MessageReference(sourceMessage), media: $0) }
        return (transformed, .message(text: text, attributes: updatedAttributes, inlineStickers: [:], mediaReference: reference, threadId: threadId, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: sourceMessage.groupingKey, correlationId: correlationId, bubbleUpEmojiOrStickersets: []))
    }
}
