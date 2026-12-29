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

public struct YoruIncomingMessage {
    public let id: Int32
    public let dialogId: Int64
    public let authorId: Int64
    public let chatTitle: String
    public let authorName: String
    public let text: String
    public let isOutgoing: Bool
    public let timestamp: Int32
}

public final class YoruPluginHooks: @unchecked Sendable {
    public static let shared = YoruPluginHooks()

    private let lock = NSLock()
    private var outgoingHook: ((PeerId, String) -> YoruOutgoingTextResult)?
    private var incomingHook: (([YoruIncomingMessage]) -> Void)?
    private var isSkipping = false

    private init() {
    }

    public func set(outgoing: ((PeerId, String) -> YoruOutgoingTextResult)?, incoming: (([YoruIncomingMessage]) -> Void)?) {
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

    func received(transaction: Transaction, accountPeerId: PeerId, messages: [StoreMessage]) {
        self.lock.lock()
        let hook = self.incomingHook
        self.lock.unlock()
        guard let hook else {
            return
        }
        let values = messages.compactMap { message -> YoruIncomingMessage? in
            guard case let .Id(id) = message.id, id.namespace == Namespaces.Message.Cloud else {
                return nil
            }
            let authorId = message.authorId ?? id.peerId
            return YoruIncomingMessage(
                id: id.id,
                dialogId: yoruDialogId(id.peerId),
                authorId: yoruDialogId(authorId),
                chatTitle: transaction.getPeer(id.peerId).flatMap { EnginePeer($0).debugDisplayTitle } ?? "",
                authorName: transaction.getPeer(authorId).flatMap { EnginePeer($0).debugDisplayTitle } ?? "",
                text: message.text,
                isOutgoing: !message.flags.contains(.Incoming),
                timestamp: message.timestamp
            )
        }
        if !values.isEmpty {
            hook(values)
        }
    }
}
