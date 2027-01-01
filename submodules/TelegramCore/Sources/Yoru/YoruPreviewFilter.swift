import Foundation
import Postbox
import SwiftSignalKit
import YoruSettings

public func yoruMessageKey(_ id: MessageId) -> String {
    return "\(id.peerId.toInt64())_\(id.namespace)_\(id.id)"
}

private func yoruHidesPreview(_ messages: [Message], accountPeerId: PeerId) -> Bool {
    guard let message = messages.last else {
        return false
    }
    let filters = YoruFilters.shared
    let key = yoruMessageKey(message.id)
    if filters.isHidden(messageKey: key) {
        return true
    }
    let dialogId = yoruDialogId(message.id.peerId)
    if filters.isRevealed(dialogId) {
        return false
    }
    if YoruFlag.hideJoinMessages.isOn, let action = message.media.first as? TelegramMediaAction {
        switch action.action {
        case .addedMembers, .removedMembers, .joinedByLink, .joinedByRequest, .joinedChannel:
            return true
        default:
            break
        }
    }
    guard YoruFlag.filtersEnabled.isOn, message.effectivelyIncoming(accountPeerId) else {
        return false
    }
    let blocked: Set<PeerId> = YoruFlag.hideFromBlocked.isOn ? YoruBlockedPeers.shared.knownBlockedPeerIds(accountPeerId: accountPeerId) : Set()
    var authors: [PeerId] = []
    if let author = message.author, author.id != message.id.peerId {
        authors.append(author.id)
    }
    if let forwardAuthor = message.forwardInfo?.author {
        authors.append(forwardAuthor.id)
    }
    if authors.contains(where: { filters.isShadowBanned(yoruDialogId($0)) || blocked.contains($0) }) {
        return true
    }
    var isBroadcast = false
    if let channel = message.peers[message.id.peerId] as? TelegramChannel, case .broadcast = channel.info {
        isBroadcast = true
    }
    guard isBroadcast || YoruFlag.filtersInChats.isOn else {
        return false
    }
    return filters.matches(yoruFilterText(messages.map { YoruFilterContent(text: $0.text, attributes: $0.attributes, media: $0.media) }), dialogId: dialogId, cacheKey: "\(key)_\(message.stableVersion)_\(messages.count)")
}

public func yoruVisibleMessages(_ messages: [EngineMessage.Id: EngineMessage], accountPeerId: EnginePeer.Id) -> [EngineMessage.Id: EngineMessage] {
    var groups: [Int64: [Message]] = [:]
    var singles: [[Message]] = []
    for message in messages.values {
        let rawMessage = message._asMessage()
        if let groupingKey = rawMessage.groupingKey {
            groups[groupingKey, default: []].append(rawMessage)
        } else {
            singles.append([rawMessage])
        }
    }
    let hiddenPeerId = YoruSyncEngine.hiddenChannel(accountPeerId: accountPeerId)
    var result = messages.filter { $0.key.peerId != hiddenPeerId }
    for group in singles + groups.values.map({ $0.sorted(by: { $0.id < $1.id }) }) where yoruHidesPreview(group, accountPeerId: accountPeerId) {
        for message in group {
            result[message.id] = nil
        }
    }
    return result
}

public func yoruPreviewMessages(_ messages: [EngineMessage], accountPeerId: EnginePeer.Id) -> [EngineMessage] {
    let rawMessages = messages.map { $0._asMessage() }
    guard let message = rawMessages.last, yoruHidesPreview(rawMessages, accountPeerId: accountPeerId) else {
        return messages
    }
    let empty = message
        .withUpdatedText("")
        .withUpdatedAttributes([])
        .withUpdatedMedia([])
        .withUpdatedForwardInfo(nil)
        .withUpdatedAuthor(nil)
        .withUpdatedStableVersion(stableVersion: message.stableVersion ^ 0x40000000)
    return [EngineMessage(empty)]
}

public func yoruRepeatingOnFilterChange<T>(_ signal: Signal<T, NoError>) -> Signal<T, NoError> {
    let changes = Signal<Void, NoError> { subscriber in
        subscriber.putNext(Void())
        let observer = NotificationCenter.default.addObserver(forName: yoruFiltersDidChangeNotification, object: nil, queue: nil, using: { _ in
            subscriber.putNext(Void())
        })
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    return combineLatest(signal, changes)
    |> map { value, _ -> T in
        return value
    }
}
