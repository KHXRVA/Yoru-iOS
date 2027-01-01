import Foundation
import Postbox

public final class YoruShotMessageAttribute: MessageAttribute {
    public let hidesDate: Bool

    public init(hidesDate: Bool) {
        self.hidesDate = hidesDate
    }

    required public init(decoder: PostboxDecoder) {
        self.hidesDate = decoder.decodeBoolForKey("h", orElse: false)
    }

    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeBool(self.hidesDate, forKey: "h")
    }
}

public struct YoruShotNames {
    let peer: (EnginePeer) -> TelegramUser
    let text: (String) -> String

    public init(peer: @escaping (EnginePeer) -> TelegramUser, text: @escaping (String) -> String) {
        self.peer = peer
        self.text = text
    }
}

public extension Message {
    func yoruShotMessage(id: MessageId, stableId: UInt32, author: TelegramUser?, hidesDate: Bool, names: YoruShotNames?) -> Message {
        var peers = self.peers
        var associatedMessages = self.associatedMessages
        var forwardInfo = self.forwardInfo
        var attributes = self.attributes.filter { attribute in
            if attribute is ReactionsMessageAttribute {
                return false
            }
            return !hidesDate || !(attribute is EditedMessageAttribute || attribute is ViewCountMessageAttribute)
        }
        if let names {
            for (index, attribute) in attributes.enumerated() {
                if let attribute = attribute as? QuotedReplyMessageAttribute {
                    attributes[index] = QuotedReplyMessageAttribute(peerId: attribute.peerId, authorName: attribute.authorName.map(names.text), quote: attribute.quote, isQuote: attribute.isQuote)
                    if let peerId = attribute.peerId, let peer = peers[peerId] {
                        peers[peerId] = names.peer(EnginePeer(peer))
                    }
                } else if let attribute = attribute as? ReplyStoryAttribute, let peer = peers[attribute.storyId.peerId] {
                    peers[attribute.storyId.peerId] = names.peer(EnginePeer(peer))
                }
            }
            forwardInfo = forwardInfo?.yoruShotInfo(names: names)
            for (messageId, message) in self.associatedMessages {
                associatedMessages[messageId] = message.withUpdatedAuthor(message.author.map { names.peer(EnginePeer($0)) }).withUpdatedForwardInfo(message.forwardInfo?.yoruShotInfo(names: names))
            }
        }
        if let author {
            peers[author.id] = author
        }
        attributes.append(YoruShotMessageAttribute(hidesDate: hidesDate))
        return Message(stableId: stableId, stableVersion: self.stableVersion, id: id, globallyUniqueId: self.globallyUniqueId, groupingKey: self.groupingKey, groupInfo: self.groupInfo, threadId: self.threadId, timestamp: self.timestamp, flags: [.Incoming], tags: self.tags, globalTags: self.globalTags, localTags: self.localTags, customTags: self.customTags, forwardInfo: forwardInfo, author: author, text: self.text, attributes: attributes, media: self.media, peers: peers, associatedMessages: associatedMessages, associatedMessageIds: self.associatedMessageIds, associatedMedia: self.associatedMedia, associatedThreadInfo: self.associatedThreadInfo, associatedStories: self.associatedStories)
    }
}

private extension MessageForwardInfo {
    func yoruShotInfo(names: YoruShotNames) -> MessageForwardInfo {
        return MessageForwardInfo(author: self.author.map { names.peer(EnginePeer($0)) }, source: self.source.map { names.peer(EnginePeer($0)) }, sourceMessageId: self.sourceMessageId, date: self.date, authorSignature: self.author == nil ? self.authorSignature.map(names.text) : nil, psaType: self.psaType, flags: self.flags)
    }
}
