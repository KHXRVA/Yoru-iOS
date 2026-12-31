import Foundation
import Postbox
import SwiftSignalKit
import MtProtoKit
internal import TelegramApi
import YoruSettings

private let yoruReadMessageFunctions: Set<String> = [
    "messages.readHistory",
    "channels.readHistory",
    "messages.readDiscussion",
    "messages.readEncryptedHistory",
    "messages.readMessageContents",
    "channels.readMessageContents",
    "messages.reportReadMetrics",
    "messages.reportMusicListen",
    "feed.readFeed",
]

private let yoruReadStoryFunctions: Set<String> = [
    "stories.readStories",
    "stories.incrementStoryViews",
]

private let yoruTypingFunctions: Set<String> = [
    "messages.setTyping",
    "messages.setEncryptedTyping",
]

private let yoruAdFunctions: Set<String> = [
    "messages.getSponsoredMessages",
    "contacts.getSponsoredPeers",
    "feed.getSponsoredMessages",
]

private let yoruMessageSendingFunctions: Set<String> = [
    "messages.sendMessage",
    "messages.sendMedia",
    "messages.sendMultiMedia",
    "messages.forwardMessages",
    "messages.sendInlineBotResult",
]

extension Network {
    var yoruGhostSettings: YoruGhostSettings {
        return YoruGhostSettings.current(accountId: self.yoruAccountId.with { $0 })
    }
}

func yoruGhostShouldDrop(_ description: FunctionDescription, network: Network?) -> Bool {
    let settings = network?.yoruGhostSettings ?? YoruGhostSettings.shared
    let functionName = description.name
    if yoruReadMessageFunctions.contains(functionName) {
        return yoruShouldDrop(kind: .read, droppedByDefault: settings.suppressReadMessages, description: description)
    }
    if yoruReadStoryFunctions.contains(functionName) {
        return settings.suppressStoryViews
    }
    if yoruTypingFunctions.contains(functionName) {
        if yoruIsTypingRequiredByTelegram(description) {
            return false
        }
        return yoruShouldDrop(kind: .typing, droppedByDefault: settings.suppressTyping, description: description)
    }
    if yoruAdFunctions.contains(functionName) {
        return YoruGeneralSettings.shared.disableAds
    }
    if functionName == "account.updateStatus", settings.suppressOnlineStatus {
        return yoruIsOnlineStatusUpdate(description)
    }
    return false
}

private func yoruIsOnlineStatusUpdate(_ description: FunctionDescription) -> Bool {
    for (name, parameter) in description.parameters where name == "offline" {
        if let offline = parameter.value as? Api.Bool, case .boolFalse = offline {
            return true
        }
    }
    return false
}

private func yoruIsTypingRequiredByTelegram(_ description: FunctionDescription) -> Bool {
    for (name, parameter) in description.parameters where name == "action" {
        guard let action = parameter.value as? Api.SendMessageAction else {
            return false
        }
        switch action {
        case .speakingInGroupCallAction, .sendMessageEmojiInteraction, .sendMessageEmojiInteractionSeen:
            return true
        default:
            return false
        }
    }
    return false
}

func yoruSuppressesReadState(accountId: Int64?, peerId: PeerId) -> Bool {
    switch YoruExclusions.shared.mode(.read, peerId: peerId.toInt64()) {
    case .never:
        return true
    case .always:
        return false
    case .default:
        return YoruGhostSettings.current(accountId: accountId).suppressReadMessages
    }
}

func yoruHidesFeedEvent(accountId: Int64, peerId: PeerId, action: EngineFeedAction) -> Bool {
    if case .hideChannel = action {
        return false
    }
    return yoruSuppressesReadState(accountId: accountId, peerId: peerId)
}

func yoruSuppressesTyping(accountId: Int64?, peerId: PeerId) -> Bool {
    switch YoruExclusions.shared.mode(.typing, peerId: peerId.toInt64()) {
    case .never:
        return true
    case .always:
        return false
    case .default:
        return YoruGhostSettings.current(accountId: accountId).suppressTyping
    }
}

private func yoruShouldDrop(kind: YoruExclusions.Kind, droppedByDefault: Bool, description: FunctionDescription) -> Bool {
    let exclusions = YoruExclusions.shared
    if exclusions.hasAny(kind), let peerId = yoruRequestPeerId(description) {
        switch exclusions.mode(kind, peerId: peerId.toInt64()) {
        case .never:
            return true
        case .always:
            return false
        case .default:
            break
        }
    }
    return droppedByDefault
}

private func yoruRequestPeerId(_ description: FunctionDescription) -> PeerId? {
    for (name, parameter) in description.parameters {
        if name == "peer", let inputPeer = parameter.value as? Api.InputPeer {
            switch inputPeer {
            case let .inputPeerUser(inputPeerUserData):
                return PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(inputPeerUserData.userId))
            case let .inputPeerChat(inputPeerChatData):
                return PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(inputPeerChatData.chatId))
            case let .inputPeerChannel(inputPeerChannelData):
                return PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(inputPeerChannelData.channelId))
            default:
                return nil
            }
        }
        if name == "channel", let inputChannel = parameter.value as? Api.InputChannel {
            if case let .inputChannel(inputChannelData) = inputChannel {
                return PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(inputChannelData.channelId))
            }
            return nil
        }
    }
    return nil
}

func yoruGhostDroppedRequestResult<T>(_ type: T.Type) -> Signal<T, MTRpcError> {
    if T.self == Api.Bool.self, let value = Api.Bool.boolTrue as? T {
        return .single(value)
    }
    if T.self == [Int32].self, let value = [Int32]() as? T {
        return .single(value)
    }
    return .fail(MTRpcError(errorCode: 400, errorDescription: "YORU_GHOST_DROPPED"))
}

func yoruGhostRequestSucceeded(_ description: FunctionDescription, network: Network) {
    guard yoruMessageSendingFunctions.contains(description.name) else {
        return
    }
    let settings = network.yoruGhostSettings
    guard settings.suppressOnlineStatus else {
        return
    }
    for (name, parameter) in description.parameters where name == "scheduleDate" {
        if let _ = parameter.value as? Int32 {
            return
        }
    }
    if settings.pulseOnlineOnSend {
        let _ = network.request(Api.functions.account.updateStatus(offline: .boolFalse), bypassGhost: true).start()
        Queue.mainQueue().after(0.2, { [weak network] in
            guard let network, network.yoruGhostSettings.suppressOnlineStatus else {
                return
            }
            let _ = network.request(Api.functions.account.updateStatus(offline: .boolTrue), bypassGhost: true).start()
            YoruGhostLastSeen.shared.recordNow()
        })
    } else if settings.sendAutomaticOffline {
        let _ = network.request(Api.functions.account.updateStatus(offline: .boolTrue), bypassGhost: true).start()
        YoruGhostLastSeen.shared.recordNow()
    }
}

func yoruMarkReadAfterAction(account: Account, peerId: PeerId) {
    let accountId = account.peerId.toInt64()
    if !yoruSuppressesReadState(accountId: accountId, peerId: peerId) || !YoruGhostSettings.current(accountId: accountId).markReadAfterAction {
        return
    }
    yoruReadHistoryOnServer(account: account, peerId: peerId)
}

public func yoruIsReadStateHidden(accountPeerId: PeerId, peerId: PeerId) -> Bool {
    return yoruSuppressesReadState(accountId: accountPeerId.toInt64(), peerId: peerId)
}

public func yoruReadHistoryOnServer(account: Account, peerId: PeerId) {
    let network = account.network
    let _ = (account.postbox.transaction { transaction -> (Peer, Int32)? in
        guard let peer = transaction.getPeer(peerId), let index = transaction.getTopPeerMessageIndex(peerId: peerId, namespace: Namespaces.Message.Cloud) else {
            return nil
        }
        return (peer, index.id.id)
    }
    |> mapToSignal { [weak account] value -> Signal<Never, NoError> in
        guard let (peer, maxId) = value else {
            return .complete()
        }
        if let channel = peer as? TelegramChannel, let inputChannel = apiInputChannel(channel) {
            return network.request(Api.functions.channels.readHistory(channel: inputChannel, maxId: maxId), bypassGhost: true)
            |> `catch` { _ -> Signal<Api.Bool, NoError> in
                return .complete()
            }
            |> ignoreValues
        }
        guard let inputPeer = apiInputPeer(peer) else {
            return .complete()
        }
        return network.request(Api.functions.messages.readHistory(peer: inputPeer, maxId: maxId), bypassGhost: true)
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.messages.AffectedMessages?, NoError> in
            return .single(nil)
        }
        |> mapToSignal { result -> Signal<Never, NoError> in
            if let result {
                switch result {
                case let .affectedMessages(data):
                    account?.stateManager.addUpdateGroups([.updatePts(pts: data.pts, ptsCount: data.ptsCount)])
                }
            }
            return .complete()
        }
    }).start()
}
