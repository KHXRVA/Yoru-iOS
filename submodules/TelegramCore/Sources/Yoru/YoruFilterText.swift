import Foundation
import Postbox
import YoruSettings

public struct YoruFilterContent {
    public let text: String
    public let attributes: [MessageAttribute]
    public let media: [Media]

    public init(text: String, attributes: [MessageAttribute], media: [Media]) {
        self.text = text
        self.attributes = attributes
        self.media = media
    }
}

private func yoruMessageType(_ content: YoruFilterContent) -> Int {
    for media in content.media {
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

private func yoruPlainText(_ content: YoruFilterContent) -> String {
    var text = content.text
    let source = content.text as NSString
    for attribute in content.attributes {
        guard let entities = (attribute as? TextEntitiesMessageAttribute)?.entities else {
            continue
        }
        for entity in entities {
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
    }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

public func yoruFilterText(_ contents: [YoruFilterContent]) -> String {
    var text = contents.map { yoruPlainText($0) }.filter { !$0.isEmpty }.joined(separator: "\n")
    guard let content = contents.first else {
        return text
    }
    for attribute in content.attributes {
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
    return text + "\n<type>\(yoruMessageType(content))</type>"
}

func yoruRecordHiddenUnread(transaction: Transaction, accountPeerId: PeerId, messages: [StoreMessage]) {
    guard YoruFlag.filtersEnabled.isOn, YoruFlag.hideFilteredFromCounter.isOn else {
        return
    }
    let filters = YoruFilters.shared
    let blocked = YoruFlag.hideFromBlocked.isOn ? YoruBlockedPeers.shared.knownBlockedPeerIds(accountPeerId: accountPeerId) : Set()
    var groups: [Int64: [StoreMessage]] = [:]
    for message in messages {
        if let groupingKey = message.groupingKey {
            groups[groupingKey, default: []].append(message)
        }
    }
    var hidden: [PeerId: [Int32]] = [:]
    for message in messages {
        guard case let .Id(id) = message.id, id.namespace == Namespaces.Message.Cloud, message.flags.contains(.Incoming) else {
            continue
        }
        let dialogId = yoruDialogId(id.peerId)
        let authors = [message.authorId, message.forwardInfo?.authorId].compactMap { $0 }.filter { $0 != id.peerId }
        if authors.contains(where: { filters.isShadowBanned(yoruDialogId($0)) || blocked.contains($0) }) {
            hidden[id.peerId, default: []].append(id.id)
            continue
        }
        var isBroadcast = false
        if let channel = transaction.getPeer(id.peerId) as? TelegramChannel, case .broadcast = channel.info {
            isBroadcast = true
        }
        guard isBroadcast || YoruFlag.filtersInChats.isOn else {
            continue
        }
        let group = message.groupingKey.flatMap { groups[$0] } ?? [message]
        let text = yoruFilterText(group.map { YoruFilterContent(text: $0.text, attributes: $0.attributes, media: $0.media) })
        if filters.matches(text, dialogId: dialogId, cacheKey: "unread_\(id.peerId.toInt64())_\(id.id)_\(group.count)") {
            hidden[id.peerId, default: []].append(id.id)
        }
    }
    for (peerId, ids) in hidden {
        let readId = transaction.getCombinedPeerReadState(peerId).map { yoruIncomingReadId($0) } ?? 0
        YoruHiddenUnread.shared.add(ids, accountId: accountPeerId.toInt64(), peerId: peerId.toInt64(), readId: readId)
    }
}

func yoruIncomingReadId(_ state: CombinedPeerReadState) -> Int32 {
    for (namespace, state) in state.states where namespace == Namespaces.Message.Cloud {
        if case let .idBased(maxIncomingReadId, _, _, _, _) = state {
            return maxIncomingReadId
        }
    }
    return Int32.max
}
