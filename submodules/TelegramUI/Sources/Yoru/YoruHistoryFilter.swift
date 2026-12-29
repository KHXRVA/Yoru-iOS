import Foundation
import Postbox
import TelegramCore
import AccountContext
import YoruSettings
import YoruSettingsUI

func yoruMessageKey(_ id: MessageId) -> String {
    return "\(id.peerId.toInt64())_\(id.namespace)_\(id.id)"
}

private func yoruMessageType(_ message: Message) -> Int {
    for media in message.media {
        if media is TelegramMediaAction {
            return 10
        } else if media is TelegramMediaPaidContent {
            return 29
        } else if media is TelegramMediaGiveaway {
            return 26
        } else if media is TelegramMediaDice {
            return 15
        } else if media is TelegramMediaImage {
            return 1
        } else if media is TelegramMediaMap {
            return 4
        } else if media is TelegramMediaContact {
            return 12
        } else if media is TelegramMediaPoll || media is TelegramMediaTodo {
            return 17
        } else if media is TelegramMediaStory {
            return 23
        } else if let file = media as? TelegramMediaFile {
            if file.isInstantVideo {
                return 5
            } else if file.isVoice {
                return 2
            } else if file.isAnimatedSticker || file.isVideoSticker {
                return 15
            } else if file.isSticker {
                return 13
            } else if file.isMusic {
                return 14
            } else if file.isAnimated {
                return 8
            } else if file.isVideo {
                return 3
            }
            return 9
        }
    }
    return 0
}

private func yoruFilterText(_ message: Message) -> String {
    var text = message.text
    let source = message.text as NSString
    for entity in message.textEntitiesAttribute?.entities ?? [] {
        switch entity.type {
        case .Url:
            let lower = max(0, entity.range.lowerBound)
            let upper = min(source.length, entity.range.upperBound)
            if lower < upper {
                text += "\n" + source.substring(with: NSRange(location: lower, length: upper - lower))
            }
        case let .TextUrl(url):
            text += "\n" + url
        default:
            break
        }
    }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

func yoruFilterText(messages: [Message]) -> String {
    var text = messages.map { yoruFilterText($0) }.filter { !$0.isEmpty }.joined(separator: "\n")
    guard let message = messages.first else {
        return text
    }
    for attribute in message.attributes {
        if let markup = attribute as? ReplyMarkupMessageAttribute {
            for row in markup.rows {
                for button in row.buttons {
                    var data = ""
                    if case let .url(url) = button.action {
                        data = url
                    }
                    text += "<button>\(button.title) \(data)</button>\n"
                }
            }
        }
    }
    return text + "\n<type>\(yoruMessageType(message))</type>"
}

struct YoruHistoryFilter {
    private let accountPeerId: PeerId
    private let hiddenIds: Set<MessageId>
    private let hidesReactions: Bool
    private let cleansText: Bool

    init(context: AccountContext, chatPeer: Peer?, messages: [Message]) {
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

        var hidden = Set<MessageId>()
        var groups: [Int64: [Message]] = [:]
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
            var authors: [PeerId] = []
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

    func hides(_ message: Message) -> Bool {
        return self.hiddenIds.contains(message.id)
    }

    func adjusted(_ message: Message) -> Message {
        var message = message
        if self.hidesReactions, message.attributes.contains(where: { ($0 as? ReactionsMessageAttribute)?.isTags == false }) {
            message = message.withUpdatedAttributes(message.attributes.filter { ($0 as? ReactionsMessageAttribute)?.isTags != false })
        }
        if self.cleansText, !message.text.isEmpty, let clean = YoruCleanText(message.text) {
            let attributes = message.attributes.map { attribute -> MessageAttribute in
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
