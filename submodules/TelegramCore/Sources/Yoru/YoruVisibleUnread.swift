import Foundation
import Postbox
import SwiftSignalKit
import YoruSettings

private func yoruCurrentHiddenUnreadPeerIds(accountPeerId: PeerId) -> Set<PeerId> {
    guard YoruFlag.filtersEnabled.isOn, YoruFlag.hideFilteredFromCounter.isOn else {
        return []
    }
    return Set(YoruHiddenUnread.shared.peerIds(accountId: accountPeerId.toInt64()).map { PeerId($0) })
}

public func yoruHasHiddenUnread(accountPeerId: EnginePeer.Id) -> Bool {
    return !yoruCurrentHiddenUnreadPeerIds(accountPeerId: accountPeerId).isEmpty
}

public func yoruHiddenUnreadPeerIds(accountPeerId: EnginePeer.Id) -> Signal<Set<EnginePeer.Id>, NoError> {
    return Signal<Set<PeerId>, NoError> { subscriber in
        subscriber.putNext(yoruCurrentHiddenUnreadPeerIds(accountPeerId: accountPeerId))
        let observers = [yoruHiddenUnreadDidChangeNotification, yoruSettingsDidChangeNotification].map { name in
            return NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil, using: { _ in
                subscriber.putNext(yoruCurrentHiddenUnreadPeerIds(accountPeerId: accountPeerId))
            })
        }
        return ActionDisposable {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }
    |> distinctUntilChanged
}

public func yoruVisibleTotalUnreadState(postbox: Postbox, transaction: Transaction, accountPeerId: PeerId) -> ChatListTotalUnreadState {
    var state = transaction.getTotalUnreadState(groupId: .root)
    let peerIds = yoruCurrentHiddenUnreadPeerIds(accountPeerId: accountPeerId)
    if peerIds.isEmpty {
        return state
    }
    let globalSettings = transaction.getGlobalNotificationSettings()
    for peerId in peerIds {
        guard let (groupId, _) = transaction.getPeerChatListIndex(peerId), groupId == .root, let peer = transaction.getPeer(peerId), let readState = transaction.getCombinedPeerReadState(peerId) else {
            continue
        }
        if postbox.seedConfiguration.peerSummaryIsThreadBased(peer, peer.associatedPeerId.flatMap { transaction.getPeer($0) }).value {
            continue
        }
        let counters = EnginePeerReadCounters(state: readState, isMuted: false)
        let hiddenCount = counters.yoruHiddenCount(accountPeerId: accountPeerId, peerId: peerId)
        guard hiddenCount > 0 else {
            continue
        }
        let mark: Int32 = readState.markedUnread ? 1 : 0
        let hiddenMessages = max(readState.count, mark) - max(readState.count - hiddenCount, mark)
        let hiddenChats: Int32 = counters.yoruIsFullyHidden(accountPeerId: accountPeerId, peerId: peerId) ? 1 : 0
        let isMuted = resolvedIsRemovedFromTotalUnreadCount(globalSettings: globalSettings, peer: peer, peerSettings: transaction.getPeerNotificationSettings(id: peerId))
        for tag in postbox.seedConfiguration.peerSummaryCounterTags(peer, transaction.isPeerContact(peerId: peerId)) {
            state.yoruSubtract(tag: tag, messages: hiddenMessages, chats: hiddenChats, isMuted: isMuted)
        }
    }
    return state
}

public func yoruTotalReadCounters(engine: TelegramEngine) -> Signal<EngineTotalReadCounters, NoError> {
    let account = engine.account
    return yoruHiddenUnreadPeerIds(accountPeerId: account.peerId)
    |> mapToSignal { peerIds -> Signal<EngineTotalReadCounters, NoError> in
        if peerIds.isEmpty {
            return engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.TotalReadCounters())
        }
        let key: PostboxViewKey = .unreadCounts(items: [.total(nil)] + peerIds.map { .peer(id: $0, handleThreads: false) })
        return account.postbox.combinedView(keys: [key])
        |> mapToSignal { _ -> Signal<EngineTotalReadCounters, NoError> in
            return account.postbox.transaction { transaction -> EngineTotalReadCounters in
                return EngineTotalReadCounters(state: yoruVisibleTotalUnreadState(postbox: account.postbox, transaction: transaction, accountPeerId: account.peerId))
            }
        }
    }
}

public extension EngineChatListTotalUnreadState {
    mutating func yoruSubtract(tag: EnginePeerSummaryCounterTags, messages: Int32, chats: Int32, isMuted: Bool) {
        func reduced(_ counters: ChatListTotalUnreadCounters) -> ChatListTotalUnreadCounters {
            return ChatListTotalUnreadCounters(messageCount: max(0, counters.messageCount - messages), chatCount: max(0, counters.chatCount - chats))
        }
        self.absoluteCounters[tag] = self.absoluteCounters[tag].map(reduced)
        if !isMuted {
            self.filteredCounters[tag] = self.filteredCounters[tag].map(reduced)
        }
    }
}
