import Foundation
import Postbox
import SwiftSignalKit
import YoruSettings

public func yoruDialogId(_ peerId: PeerId) -> Int64 {
    let value = peerId.id._internalGetInt64Value()
    return peerId.namespace == Namespaces.Peer.CloudUser ? value : -value
}

public enum YoruOutgoingTextResult {
    case unchanged
    case text(String)
    case cancel
}

public enum YoruMessageEvent: String {
    case message
    case edited
    case deleted
}

public struct YoruIncomingMessage {
    public let id: Int32
    public let dialogId: Int64
    public let authorId: Int64
    public let chatTitle: String
    public let authorName: String
    public let text: String
    public let isOutgoing: Bool
    public let timestamp: Int32
    public let replyToId: Int32?

    init(id: MessageId, authorId: PeerId, chat: Peer?, author: Peer?, text: String, flags: StoreMessageFlags, timestamp: Int32, attributes: [MessageAttribute]) {
        self.id = id.id
        self.dialogId = yoruDialogId(id.peerId)
        self.authorId = yoruDialogId(authorId)
        self.chatTitle = chat.flatMap { EnginePeer($0).debugDisplayTitle } ?? ""
        self.authorName = author.flatMap { EnginePeer($0).debugDisplayTitle } ?? ""
        self.text = text
        self.isOutgoing = !flags.contains(.Incoming)
        self.timestamp = timestamp
        self.replyToId = attributes.compactMap { ($0 as? ReplyMessageAttribute)?.messageId.id }.first
    }

    public init(_ message: Message) {
        self.init(id: message.id, authorId: message.author?.id ?? message.id.peerId, chat: message.peers[message.id.peerId], author: message.author, text: message.text, flags: StoreMessageFlags(message.flags), timestamp: message.timestamp, attributes: message.attributes)
    }
}

public func yoruRecentMessages(account: Account, peerId: PeerId, limit: Int) -> Signal<[YoruIncomingMessage], NoError> {
    return account.postbox.transaction { transaction -> [YoruIncomingMessage] in
        var result: [YoruIncomingMessage] = []
        transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: limit, { message in
            if result.count < limit {
                result.append(YoruIncomingMessage(message))
            }
            return result.count < limit
        })
        return result.sorted(by: { $0.id < $1.id })
    }
}

public final class YoruPluginHooks: @unchecked Sendable {
    public static let shared = YoruPluginHooks()

    private let lock = NSLock()
    private var outgoingHook: ((PeerId, String) -> YoruOutgoingTextResult)?
    private var incomingHook: ((YoruMessageEvent, [YoruIncomingMessage]) -> Void)?
    private var isSkipping = false

    private init() {
    }

    public func set(outgoing: ((PeerId, String) -> YoruOutgoingTextResult)?, incoming: ((YoruMessageEvent, [YoruIncomingMessage]) -> Void)?) {
        self.lock.lock()
        self.outgoingHook = outgoing
        self.incomingHook = incoming
        self.lock.unlock()
    }

    public func skippingOutgoing<T>(_ f: () -> T) -> T {
        self.lock.lock()
        self.isSkipping = true
        self.lock.unlock()
        let result = f()
        self.lock.lock()
        self.isSkipping = false
        self.lock.unlock()
        return result
    }

    func transform(peerId: PeerId, messages: [EnqueueMessage]) -> [EnqueueMessage] {
        self.lock.lock()
        let hook = self.isSkipping ? nil : self.outgoingHook
        self.lock.unlock()
        let improvesLinks = YoruFlag.improveLinks.isOn
        if hook == nil && !improvesLinks {
            return messages
        }
        return messages.compactMap { message -> EnqueueMessage? in
            guard case let .message(text, attributes, inlineStickers, mediaReference, threadId, replyToMessageId, replyToStoryId, localGroupingKey, correlationId, bubbleUpEmojiOrStickersets) = message, !text.isEmpty else {
                return message
            }
            var outcome = hook?(peerId, text) ?? .unchanged
            if improvesLinks {
                switch outcome {
                case .unchanged:
                    outcome = .text(yoruImprovedLinks(text))
                case let .text(value):
                    outcome = .text(yoruImprovedLinks(value))
                case .cancel:
                    break
                }
            }
            switch outcome {
            case .unchanged:
                return message
            case .cancel:
                return nil
            case let .text(updatedText):
                if updatedText == text {
                    return message
                }
                if updatedText.isEmpty && mediaReference == nil {
                    return nil
                }
                return .message(text: updatedText, attributes: attributes.filter { !($0 is TextEntitiesMessageAttribute) }, inlineStickers: inlineStickers, mediaReference: mediaReference, threadId: threadId, replyToMessageId: replyToMessageId, replyToStoryId: replyToStoryId, localGroupingKey: localGroupingKey, correlationId: correlationId, bubbleUpEmojiOrStickersets: bubbleUpEmojiOrStickersets)
            }
        }
    }

    private var currentIncomingHook: ((YoruMessageEvent, [YoruIncomingMessage]) -> Void)? {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.incomingHook
    }

    func received(transaction: Transaction, messages: [StoreMessage]) {
        guard let hook = self.currentIncomingHook else {
            return
        }
        let values = messages.compactMap { message -> YoruIncomingMessage? in
            guard case let .Id(id) = message.id, id.namespace == Namespaces.Message.Cloud, !YoruSyncEngine.isChannel(id.peerId) else {
                return nil
            }
            let authorId = message.authorId ?? id.peerId
            return YoruIncomingMessage(id: id, authorId: authorId, chat: transaction.getPeer(id.peerId), author: transaction.getPeer(authorId), text: message.text, flags: message.flags, timestamp: message.timestamp, attributes: message.attributes)
        }
        if !values.isEmpty {
            hook(.message, values)
        }
    }

    func deleted(_ message: Message) {
        self.currentIncomingHook?(.deleted, [YoruIncomingMessage(message)])
    }

    func edited(previous: Message, updated: StoreMessage) {
        if previous.text == updated.text || previous.id.namespace != Namespaces.Message.Cloud {
            return
        }
        self.currentIncomingHook?(.edited, [YoruIncomingMessage(previous.withUpdatedText(updated.text))])
    }
}
