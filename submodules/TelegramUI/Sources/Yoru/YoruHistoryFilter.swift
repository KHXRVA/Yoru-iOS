import Foundation
import TelegramCore
import AccountContext
import YoruSettings
import YoruSettingsUI

func yoruMessageKey(_ id: EngineMessage.Id) -> String {
    return "\(id.peerId.toInt64())_\(id.namespace)_\(id.id)"
}

func yoruFilterText(messages: [EngineRawMessage]) -> String {
    return yoruFilterText(messages.map { YoruFilterContent(text: $0.text, attributes: $0.attributes, media: $0.media) })
}

struct YoruHistoryFilter {
    private let accountPeerId: EnginePeer.Id
    private let hiddenIds: Set<EngineMessage.Id>
    private let hidesReactions: Bool
    private let cleansText: Bool

    init(context: AccountContext, chatPeer: EngineRawPeer?, messages: [EngineRawMessage]) {
        self.accountPeerId = context.account.peerId
        self.hidesReactions = yoruHidesReactions(inChatWith: chatPeer)
        self.cleansText = YoruFlag.filterZalgo.isOn

        let filters = YoruFilters.shared
        let filtersEnabled = YoruFlag.filtersEnabled.isOn
        let hidesJoins = YoruFlag.hideJoinMessages.isOn
        var isBroadcast = false
        if let channel = chatPeer as? TelegramChannel, case .broadcast = channel.info {
            isBroadcast = true
        }
        let filtersText = filtersEnabled && (isBroadcast || YoruFlag.filtersInChats.isOn)
        let blocked = filtersEnabled && YoruFlag.hideFromBlocked.isOn ? YoruBlockedPeers.shared.blockedPeerIds(account: context.account) : Set()

        var hidden = Set<EngineMessage.Id>()
        var groups: [Int64: [EngineRawMessage]] = [:]
        if filtersText {
            for message in messages {
                if let groupingKey = message.groupingKey {
                    groups[groupingKey, default: []].append(message)
                }
            }
        }
        for message in messages {
            if filters.isHidden(messageKey: yoruMessageKey(message.id)) {
                hidden.insert(message.id)
                continue
            }
            let dialogId = yoruDialogId(message.id.peerId)
            if filters.isRevealed(dialogId) {
                continue
            }
            if hidesJoins, let action = message.media.first as? TelegramMediaAction {
                switch action.action {
                case .addedMembers, .removedMembers, .joinedByLink, .joinedByRequest, .joinedChannel:
                    hidden.insert(message.id)
                    continue
                default:
                    break
                }
            }
            if !filtersEnabled || !message.effectivelyIncoming(context.account.peerId) {
                continue
            }
            var authors: [EnginePeer.Id] = []
            if let author = message.author, author.id != message.id.peerId {
                authors.append(author.id)
            }
            if let forwardAuthor = message.forwardInfo?.author {
                authors.append(forwardAuthor.id)
            }
            if authors.contains(where: { filters.isShadowBanned(yoruDialogId($0)) || blocked.contains($0) }) {
                hidden.insert(message.id)
                continue
            }
            if filtersText {
                let group = message.groupingKey.flatMap { groups[$0] } ?? [message]
                if filters.matches(yoruFilterText(messages: group), dialogId: dialogId, cacheKey: "\(yoruMessageKey(message.id))_\(message.stableVersion)_\(group.count)") {
                    hidden.insert(message.id)
                }
            }
        }
        self.hiddenIds = hidden
    }

    func hides(_ message: EngineRawMessage) -> Bool {
        return self.hiddenIds.contains(message.id)
    }

    func adjusted(_ message: EngineRawMessage) -> EngineRawMessage {
        var message = message
        if self.hidesReactions, message.attributes.contains(where: { ($0 as? ReactionsMessageAttribute)?.isTags == false }) {
            message = message.withUpdatedAttributes(message.attributes.filter { ($0 as? ReactionsMessageAttribute)?.isTags != false })
        }
        if self.cleansText, !message.text.isEmpty, let clean = YoruCleanText(message.text) {
            let attributes = message.attributes.map { attribute -> EngineMessage.Attribute in
                guard let attribute = attribute as? TextEntitiesMessageAttribute else {
                    return attribute
                }
                return TextEntitiesMessageAttribute(entities: attribute.entities.map { entity in
                    let lower = clean.offset(entity.range.lowerBound)
                    return MessageTextEntity(range: lower ..< max(lower, clean.offset(entity.range.upperBound)), type: entity.type)
                })
            }
            message = message.withUpdatedText(clean.text).withUpdatedAttributes(attributes)
        }
        return message
    }
}
