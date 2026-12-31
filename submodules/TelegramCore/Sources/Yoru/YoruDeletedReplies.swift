import Foundation
import Postbox

private let yoruQuoteLength = 100

func yoruQuotedDeletedReplies(transaction: Transaction, peerId: PeerId, messages: [(Bool, EnqueueMessage)]) -> [(Bool, EnqueueMessage)] {
    var quotedGroups = Set<Int64>()
    return messages.map { transformed, message in
        guard case let .message(text, attributes, inlineStickers, mediaReference, threadId, replyToMessageId, replyToStoryId, localGroupingKey, correlationId, bubbleUpEmojiOrStickersets) = message, let reply = replyToMessageId, let repliedMessage = transaction.getMessage(reply.messageId), repliedMessage.yoruDeletedDate != nil else {
            return (transformed, message)
        }
        var updatedText = text
        var updatedAttributes = attributes
        let isQuoted = localGroupingKey.flatMap { !quotedGroups.insert($0).inserted } ?? false
        if !isQuoted && yoruAcceptsQuote(attributes: attributes, media: mediaReference?.media) {
            let quote = yoruQuote(peerId: peerId, message: repliedMessage, text: reply.quote?.text)
            let separator = text.isEmpty ? "" : "\n"
            let offset = (quote.text as NSString).length + (separator as NSString).length
            let entities = (attributes.first(where: { $0 is TextEntitiesMessageAttribute }) as? TextEntitiesMessageAttribute)?.entities ?? []
            let shiftedEntities = entities.map { entity in
                return MessageTextEntity(range: (entity.range.lowerBound + offset) ..< (entity.range.upperBound + offset), type: entity.type)
            }
            updatedText = quote.text + separator + text
            updatedAttributes = attributes.filter { !($0 is TextEntitiesMessageAttribute) } + [TextEntitiesMessageAttribute(entities: quote.entities + shiftedEntities)]
        }
        let threadReply = threadId.flatMap { threadId -> EngineMessageReplySubject? in
            guard peerId.namespace == Namespaces.Peer.CloudChannel else {
                return nil
            }
            return EngineMessageReplySubject(messageId: MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: Int32(clamping: threadId)), quote: nil, innerSubject: nil)
        }
        return (transformed, .message(text: updatedText, attributes: updatedAttributes, inlineStickers: inlineStickers, mediaReference: mediaReference, threadId: threadId, replyToMessageId: threadReply, replyToStoryId: replyToStoryId, localGroupingKey: localGroupingKey, correlationId: correlationId, bubbleUpEmojiOrStickersets: bubbleUpEmojiOrStickersets))
    }
}

private func yoruAcceptsQuote(attributes: [MessageAttribute], media: Media?) -> Bool {
    if attributes.contains(where: { $0 is RichTextMessageAttribute || $0 is OutgoingChatContextResultMessageAttribute }) {
        return false
    }
    guard let media else {
        return true
    }
    if let file = media as? TelegramMediaFile {
        return !(file.isSticker || file.isAnimatedSticker || file.isVideoSticker || file.isInstantVideo || file.isVoice)
    }
    return media is TelegramMediaImage || media is TelegramMediaWebpage
}

private func yoruQuote(peerId: PeerId, message: Message, text: String?) -> (text: String, entities: [MessageTextEntity]) {
    var content = text ?? message.text
    if content.isEmpty {
        content = yoruMediaSymbol(message.media)
    }
    if content.count > yoruQuoteLength {
        content = String(content.prefix(yoruQuoteLength - 1)) + "\u{2026}"
    }
    var name = ""
    if peerId.namespace != Namespaces.Peer.CloudUser || message.id.peerId != peerId {
        name = message.author?.debugDisplayTitle ?? ""
    }
    if name.isEmpty {
        return (content, [MessageTextEntity(range: 0 ..< (content as NSString).length, type: .BlockQuote(isCollapsed: false))])
    }
    let result = name + "\n" + content
    let nameRange = 0 ..< (name as NSString).length
    var entities = [
        MessageTextEntity(range: 0 ..< (result as NSString).length, type: .BlockQuote(isCollapsed: false)),
        MessageTextEntity(range: nameRange, type: .Bold),
    ]
    if let author = message.author as? TelegramUser {
        entities.append(MessageTextEntity(range: nameRange, type: .TextMention(peerId: author.id)))
    }
    return (result, entities)
}

private func yoruMediaSymbol(_ media: [Media]) -> String {
    for item in media {
        if item is TelegramMediaImage {
            return "\u{1F4F7}"
        } else if let file = item as? TelegramMediaFile {
            if file.isVoice {
                return "\u{1F3A4}"
            } else if file.isInstantVideo || file.isVideo {
                return "\u{1F3A5}"
            } else if file.isAnimated {
                return "GIF"
            } else if let name = file.fileName, !file.isSticker, !file.isAnimatedSticker, !file.isVideoSticker {
                return "\u{1F4CE} " + name
            }
            return "\u{1F5BC}"
        }
    }
    return "\u{2026}"
}
