import Foundation
import Postbox
import SwiftSignalKit
import YoruSettings

private let yoruDeletedMessagesUpdates = ValuePipe<PeerId>()

func yoruRemoveKeptMessage(mediaBox: MediaBox, message: Message) {
    YoruDeletedMedia.shared(mediaBox: mediaBox).remove(message: message)
    yoruDeletedMessagesUpdates.putNext(message.id.peerId)
}

func yoruKeepDeletedMessage(transaction: Transaction, mediaBox: MediaBox, id: MessageId) -> Bool {
    if id.namespace != Namespaces.Message.Cloud {
        return false
    }
    if let state = transaction.getState() as? AuthorizedAccountState, state.peerId == id.peerId {
        return false
    }
    if YoruSyncEngine.isChannel(id.peerId) {
        return false
    }
    let exclusion = yoruSavingExclusion(peerId: id.peerId)
    if exclusion == .never || (exclusion == .default && !YoruSaveSettings.shared.saveDeletedMessages) {
        return false
    }
    guard let message = transaction.getMessage(id) else {
        return false
    }
    if message.yoruDeletedDate != nil {
        yoruStampKeptMessage(transaction: transaction, message: message)
        return true
    }
    if message.media.contains(where: { $0 is TelegramMediaAction }) {
        return false
    }
    if exclusion == .default {
        if !YoruSaveSettings.shared.saveForBots && yoruIsBotDialog(message) {
            return false
        }
        if let channel = message.peers[id.peerId] as? TelegramChannel {
            if case .broadcast = channel.info {
                if !YoruSaveSettings.shared.saveInChannels {
                    return false
                }
            } else if !YoruSaveSettings.shared.saveInComments, yoruIsDiscussionGroup(transaction: transaction, peerId: id.peerId) {
                return false
            }
        }
    }
    let deletionDate = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
    yoruMarkDeleted(transaction: transaction, mediaBox: mediaBox, id: id, date: deletionDate)
    YoruPluginHooks.shared.deleted(message)
    if let state = transaction.getState() as? AuthorizedAccountState {
        YoruSyncEngine.deleted(accountPeerId: state.peerId, message: message, date: deletionDate)
    }
    return true
}

func yoruMarkDeleted(transaction: Transaction, mediaBox: MediaBox, id: MessageId, date: Int32) {
    transaction.updateMessage(id, update: { currentMessage in
        let storeForwardInfo = currentMessage.forwardInfo.flatMap(StoreMessageForwardInfo.init)
        var attributes = currentMessage.attributes
        attributes.append(YoruDeletedMessageAttribute(date: date))
        attributes = yoruAttributesWithCurrentState(transaction: transaction, peerId: id.peerId, attributes: attributes)
        return .update(StoreMessage(id: currentMessage.id, customStableId: nil, globallyUniqueId: currentMessage.globallyUniqueId, groupingKey: currentMessage.groupingKey, threadId: currentMessage.threadId, timestamp: currentMessage.timestamp, flags: StoreMessageFlags(currentMessage.flags), tags: currentMessage.tags, globalTags: currentMessage.globalTags, localTags: currentMessage.localTags, forwardInfo: storeForwardInfo, authorId: currentMessage.author?.id, text: currentMessage.text, attributes: attributes, media: currentMessage.media))
    })
    if let message = transaction.getMessage(id) {
        YoruDeletedMedia.shared(mediaBox: mediaBox).keep(message: message)
    }
    yoruDeletedMessagesUpdates.putNext(id.peerId)
}

private func yoruIsDiscussionGroup(transaction: Transaction, peerId: PeerId) -> Bool {
    guard let cachedData = transaction.getPeerCachedData(peerId: peerId) as? CachedChannelData, case let .known(linkedPeerId) = cachedData.linkedDiscussionPeerId else {
        return false
    }
    return linkedPeerId != nil
}

public func yoruDeletedMessages(account: Account, peerId: PeerId) -> Signal<[Message], NoError> {
    let postbox = account.postbox
    let updates = yoruDeletedMessagesUpdates.signal()
    |> filter { $0 == peerId }
    return (.single(peerId) |> then(updates))
    |> mapToThrottled { peerId -> Signal<[Message], NoError> in
        return postbox.transaction { transaction -> [Message] in
            var result: [Message] = []
            transaction.withAllMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, reversed: true, { message in
                if message.yoruDeletedDate != nil {
                    result.append(message)
                }
                return result.count < 3000
            })
            return result.reversed()
        }
    }
}

public func yoruClearDeletedMessages(account: Account, peerId: PeerId) -> Signal<Int, NoError> {
    let mediaBox = account.postbox.mediaBox
    let stateManager = account.stateManager
    return account.postbox.transaction { transaction -> Int in
        var ids: [MessageId] = []
        transaction.withAllMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, { message in
            if message.yoruDeletedDate != nil {
                ids.append(message.id)
                yoruRemoveKeptMessage(mediaBox: mediaBox, message: message)
            }
            return true
        })
        if !ids.isEmpty {
            _internal_deleteMessages(transaction: transaction, mediaBox: mediaBox, ids: ids)
            stateManager?.notifyDeletedMessages(messageIds: ids)
        }
        return ids.count
    }
}

func yoruSavingExclusion(peerId: PeerId) -> YoruExclusions.Mode {
    return YoruExclusions.shared.mode(.saving, peerId: peerId.toInt64())
}

func yoruIsBotDialog(_ message: Message) -> Bool {
    if let user = message.peers[message.id.peerId] as? TelegramUser, user.botInfo != nil {
        return true
    }
    return false
}

func yoruGlobalIdsToDelete(transaction: Transaction, mediaBox: MediaBox, ids: [Int32]) -> [Int32] {
    return ids.filter { globalId in
        guard let messageId = transaction.messageIdsForGlobalIds([globalId]).first else {
            return true
        }
        if yoruKeepDeletedMessage(transaction: transaction, mediaBox: mediaBox, id: messageId) {
            return false
        }
        YoruHiddenUnread.shared.remove(messageId.id, peerId: messageId.peerId.toInt64())
        return true
    }
}

func yoruAttributesWithCurrentState(transaction: Transaction, peerId: PeerId, attributes: [MessageAttribute]) -> [MessageAttribute] {
    guard let pts = (transaction.getPeerChatState(peerId) as? ChannelState)?.pts else {
        return attributes
    }
    return attributes.filter { !($0 is ChannelMessageStateVersionAttribute) } + [ChannelMessageStateVersionAttribute(pts: pts)]
}

private func yoruStampKeptMessage(transaction: Transaction, message: Message) {
    guard let pts = (transaction.getPeerChatState(message.id.peerId) as? ChannelState)?.pts else {
        return
    }
    if message.attributes.contains(where: { ($0 as? ChannelMessageStateVersionAttribute)?.pts == pts }) {
        return
    }
    transaction.updateMessage(message.id, update: { currentMessage in
        let storeForwardInfo = currentMessage.forwardInfo.flatMap(StoreMessageForwardInfo.init)
        let attributes = yoruAttributesWithCurrentState(transaction: transaction, peerId: currentMessage.id.peerId, attributes: currentMessage.attributes)
        return .update(StoreMessage(id: currentMessage.id, customStableId: nil, globallyUniqueId: currentMessage.globallyUniqueId, groupingKey: currentMessage.groupingKey, threadId: currentMessage.threadId, timestamp: currentMessage.timestamp, flags: StoreMessageFlags(currentMessage.flags), tags: currentMessage.tags, globalTags: currentMessage.globalTags, localTags: currentMessage.localTags, forwardInfo: storeForwardInfo, authorId: currentMessage.author?.id, text: currentMessage.text, attributes: attributes, media: currentMessage.media))
    })
}
