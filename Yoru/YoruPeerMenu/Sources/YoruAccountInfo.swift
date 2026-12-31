import Foundation
import SwiftSignalKit
import TelegramCore
import LocalizedPeerData
import AccountContext
import UndoUI
import YoruSettings

private let yoruDateBotName = "ayugrambot"

public func yoruPeerIdText(_ peer: EnginePeer) -> String? {
    let id = String(peer.id.id._internalGetInt64Value())
    switch peer {
    case .user, .legacyGroup:
        return id
    case .channel:
        return "-100" + id
    default:
        return nil
    }
}

public func yoruDatacenterText(_ peer: EnginePeer) -> String? {
    guard let resource = peer.smallProfileImage?.resource as? CloudPeerPhotoSizeMediaResource else {
        return nil
    }
    switch resource.datacenterId {
    case 1, 3:
        return "DC\(resource.datacenterId), Miami FL, USA"
    case 2, 4:
        return "DC\(resource.datacenterId), Amsterdam, NL"
    case 5:
        return "DC5, Singapore, SG"
    default:
        return "DC\(resource.datacenterId)"
    }
}

public func yoruPeerHasDate(_ peer: EnginePeer) -> Bool {
    switch peer {
    case let .user(user):
        return user.botInfo == nil && !user.flags.contains(.isSupport)
    case let .channel(channel):
        return channel.creationDate > 0
    case let .legacyGroup(group):
        return group.creationDate > 0
    default:
        return false
    }
}

public func yoruShowPeerDate(context: AccountContext, peer: EnginePeer, estimate: Int64?) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
    let name = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
    let show: (String, Date) -> Void = { key, date in
        let text = yoruText(key, lang).replacingOccurrences(of: "{date}", with: yoruDayText(date, lang: lang)).replacingOccurrences(of: "{name}", with: name)
        context.sharedContext.presentGlobalController(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: 5.0, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), nil)
    }
    switch peer {
    case .user:
        let suffix = peer.id == context.account.peerId ? ".self" : ""
        let _ = (yoruRegistrationDate(context: context, userId: peer.id.id._internalGetInt64Value())
        |> deliverOnMainQueue).start(next: { result in
            if let result {
                show("date." + result.kind + suffix, result.date)
            } else if let estimate {
                show("date.about" + suffix, Date(timeIntervalSince1970: TimeInterval(estimate)))
            }
        })
    case let .channel(channel):
        let isJoined = channel.participationStatus == .member && !channel.flags.contains(.isCreator)
        show(isJoined ? "date.joined" : "date.created", Date(timeIntervalSince1970: TimeInterval(channel.creationDate)))
    case let .legacyGroup(group):
        show("date.created", Date(timeIntervalSince1970: TimeInterval(group.creationDate)))
    default:
        break
    }
}

private func yoruDayText(_ date: Date, lang: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: lang.hasPrefix("ru") ? "ru_RU" : "en_GB")
    formatter.dateFormat = "d MMMM yyyy"
    return formatter.string(from: date)
}

private struct YoruRegistrationDate {
    let kind: String
    let date: Date
}

private func yoruRegistrationDate(context: AccountContext, userId: Int64) -> Signal<YoruRegistrationDate?, NoError> {
    let accountPeerId = context.account.peerId
    return context.engine.peers.resolvePeerByName(name: yoruDateBotName, referrer: nil)
    |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
        switch result {
        case .progress:
            return .complete()
        case let .result(peer):
            return .single(peer)
        }
    }
    |> take(1)
    |> mapToSignal { bot -> Signal<YoruRegistrationDate?, NoError> in
        guard let bot else {
            return .single(nil)
        }
        return context.engine.messages.requestChatContextResults(botId: bot.id, peerId: accountPeerId, query: "regdate \(userId)", offset: "")
        |> map { result -> YoruRegistrationDate? in
            for item in result?.results.results ?? [] {
                if case let .text(text, _, _, _, _, _) = item.message, let date = yoruParsedRegistrationDate(text) {
                    return date
                }
            }
            return nil
        }
        |> `catch` { _ -> Signal<YoruRegistrationDate?, NoError> in
            return .single(nil)
        }
    }
    |> take(1)
    |> timeout(8.0, queue: .mainQueue(), alternate: .single(nil))
}

private func yoruParsedRegistrationDate(_ text: String) -> YoruRegistrationDate? {
    guard let data = text.data(using: .utf8), let values = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let flag = values["flag"] as? String, let value = values["date"] as? String else {
        return nil
    }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "dd.MM.yyyy"
    guard let date = formatter.date(from: value) else {
        return nil
    }
    switch flag {
    case "EXACT", "INTERPOLATED":
        return YoruRegistrationDate(kind: "about", date: date)
    case "LT":
        return YoruRegistrationDate(kind: "before", date: date)
    case "ET":
        return YoruRegistrationDate(kind: "after", date: date)
    default:
        return nil
    }
}
