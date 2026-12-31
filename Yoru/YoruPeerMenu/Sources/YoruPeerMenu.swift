import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import PresentationDataUtils
import AccountContext
import ContextUI
import UndoUI
import AppBundle
import YoruSettings

public final class YoruPeerMenuActions {
    public static let shared = YoruPeerMenuActions()

    public var filtersController: ((AccountContext, Int64) -> ViewController)?

    private init() {
    }
}

private func yoruIcon(_ name: String, destructive: Bool = false) -> (PresentationTheme) -> UIImage? {
    return { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/\(name)"), color: destructive ? theme.contextMenu.destructiveColor : theme.contextMenu.primaryColor)
    }
}

public func yoruSetGhostMode(_ value: Bool, context: AccountContext) {
    let ghost = YoruGhostSettings.current(accountId: context.account.peerId.toInt64())
    let wasHidden = ghost.suppressOnlineStatus
    ghost.setGhostModeActive(value)
    if !wasHidden && ghost.suppressOnlineStatus {
        YoruGhostLastSeen.shared.recordNow()
    }
}

public func yoruGhostMenuItem(context: AccountContext, presentationData: PresentationData) -> ContextMenuItem {
    let isActive = YoruGhostSettings.current(accountId: context.account.peerId.toInt64()).isGhostModeActive
    let lang = presentationData.strings.baseLanguageCode
    return .action(ContextMenuActionItem(text: yoruText(isActive ? "ghost.off" : "ghost.on", lang), icon: yoruIcon("Eye"), action: { _, f in
        yoruSetGhostMode(!isActive, context: context)
        f(.default)
    }))
}

public func yoruPeerMenuItem(context: AccountContext, peer: EnginePeer, presentationData: PresentationData, push: @escaping (ViewController) -> Void) -> ContextMenuItem? {
    switch peer.id.namespace {
    case Namespaces.Peer.CloudUser, Namespaces.Peer.CloudGroup, Namespaces.Peer.CloudChannel:
        break
    default:
        return nil
    }
    return .action(ContextMenuActionItem(text: "Yoru", icon: { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "YoruContextMenu"), color: theme.contextMenu.primaryColor)
    }, action: { c, _ in
        c?.pushItems(items: .single(ContextController.Items(content: .list(yoruPeerMenuItems(context: context, peer: peer, presentationData: presentationData, push: push)))))
    }))
}

private func yoruPeerMenuItems(context: AccountContext, peer: EnginePeer, presentationData: PresentationData, push: @escaping (ViewController) -> Void) -> [ContextMenuItem] {
    let lang = presentationData.strings.baseLanguageCode
    let peerId = peer.id
    let peerIdValue = peerId.toInt64()
    let dialogId = yoruDialogId(peerId)
    let isSelf = peerId == context.account.peerId

    var isUser = false
    var isBot = false
    var isGroup = false
    switch peer {
    case let .user(user):
        isUser = true
        isBot = user.botInfo != nil
    case .legacyGroup:
        isGroup = true
    case let .channel(channel):
        if case .group = channel.info {
            isGroup = true
        }
    default:
        break
    }

    let item: (String, String, @escaping () -> Void) -> ContextMenuItem = { key, icon, action in
        return .action(ContextMenuActionItem(text: yoruText(key, lang), icon: yoruIcon(icon), action: { _, f in
            action()
            f(.default)
        }))
    }
    let closing: (String, String, Bool, @escaping () -> Void) -> ContextMenuItem = { key, icon, destructive, action in
        return .action(ContextMenuActionItem(text: yoruText(key, lang), textColor: destructive ? .destructive : .primary, icon: yoruIcon(icon, destructive: destructive), action: { c, f in
            if let c {
                c.dismiss(completion: action)
            } else {
                f(.default)
                action()
            }
        }))
    }

    var groups: [[ContextMenuItem]] = []
    var filters: [ContextMenuItem] = []
    if YoruFlag.filtersEnabled.isOn && (!isUser || isBot) {
        filters.append(closing("filters.chat", "Settings", false, {
            if let controller = YoruPeerMenuActions.shared.filtersController?(context, dialogId) {
                push(controller)
            }
        }))
    }
    if !isSelf && (YoruFlag.filtersEnabled.isOn || YoruFlag.hideJoinMessages.isOn) {
        let isRevealed = YoruFilters.shared.isRevealed(dialogId)
        filters.append(item(isRevealed ? "peer.unreveal" : "peer.reveal", isRevealed ? "EyeLocked" : "Eye", {
            YoruFilters.shared.setRevealed(!isRevealed, dialogId)
        }))
    }
    groups.append(filters)

    var deleted: [ContextMenuItem] = []
    if YoruSaveSettings.shared.saveDeletedMessages || isSelf {
        if !isSelf {
            deleted.append(closing("peer.deleted.show", "Archive", false, {
                push(yoruDeletedMessagesController(context: context, peerId: peerId, lang: lang))
            }))
            let isExcluded = YoruExclusions.shared.mode(.saving, peerId: peerIdValue) == .never
            deleted.append(item(isExcluded ? "peer.deleted.save" : "peer.deleted.dontSave", isExcluded ? "Download" : "HideArchive", {
                YoruExclusions.shared.setMode(isExcluded ? .default : .never, kind: .saving, peerId: peerIdValue)
            }))
        }
        deleted.append(closing("peer.clear", "ClearMessages", true, {
            yoruConfirm(context: context, key: "peer.clear", action: {
                let _ = (yoruClearDeletedMessages(account: context.account, peerId: peerId)
                |> deliverOnMainQueue).start(next: { count in
                    yoruToast(context: context, text: "\(yoruText("peer.cleared", lang)): \(count)")
                })
            })
        }))
    }
    groups.append(deleted)

    var chat: [ContextMenuItem] = []
    if !isSelf {
        let isGhostExcluded = YoruExclusions.shared.isGhostExcluded(peerId: peerIdValue)
        chat.append(item(isGhostExcluded ? "peer.ghost.include" : "peer.ghost.exclude", "Eye", {
            YoruExclusions.shared.setGhostExcluded(!isGhostExcluded, peerId: peerIdValue)
        }))
        let isFirstOnly = YoruNotifyFirst.shared.isOn(peerId: peerIdValue)
        chat.append(item(isFirstOnly ? "peer.notifyAll" : "peer.notifyFirst", isFirstOnly ? "Unmute" : "Muted", {
            YoruNotifyFirst.shared.set(!isFirstOnly, peerId: peerIdValue)
        }))
        if YoruFlag.filtersEnabled.isOn && !isGroup {
            let isBanned = YoruFilters.shared.isShadowBanned(dialogId)
            chat.append(item(isBanned ? "menu.unshadow" : "menu.shadow", isBanned ? "User" : "Ban", {
                YoruFilters.shared.setShadowBanned(!isBanned, dialogId)
            }))
        }
    }
    groups.append(chat)

    var own: [ContextMenuItem] = []
    if isGroup {
        own.append(closing("peer.reactions", "Clear", true, {
            yoruConfirm(context: context, key: "peer.reactions", action: {
                let _ = yoruRemoveMyReactions(account: context.account, peerId: peerId).start()
            })
        }))
        own.append(closing("peer.own", "Delete", true, {
            yoruConfirm(context: context, key: "peer.own", action: {
                let _ = yoruDeleteMyMessages(context: context, peerId: peerId).start()
            })
        }))
    }
    groups.append(own)

    var items: [ContextMenuItem] = [.action(ContextMenuActionItem(text: presentationData.strings.Common_Back, icon: yoruIcon("Back"), iconPosition: .left, action: { c, _ in
        c?.popItems()
    }))]
    for group in groups where !group.isEmpty {
        items.append(.separator)
        items.append(contentsOf: group)
    }
    return items
}

private func yoruConfirm(context: AccountContext, key: String, action: @escaping () -> Void) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
    context.sharedContext.presentGlobalController(textAlertController(context: context, title: yoruText(key, lang), text: yoruText(key + ".text", lang), actions: [
        TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
        TextAlertAction(type: .destructiveAction, title: yoruText(key + ".action", lang), action: action),
    ]), nil)
}

private func yoruToast(context: AccountContext, text: String) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    context.sharedContext.presentGlobalController(UndoOverlayController(presentationData: presentationData, content: .succeed(text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), nil)
}

private func yoruDeleteMyMessages(context: AccountContext, peerId: EnginePeer.Id) -> Signal<Int, NoError> {
    let accountPeerId = context.account.peerId
    func step(deleted: Set<EngineMessage.Id>, iteration: Int) -> Signal<Int, NoError> {
        if iteration >= 200 {
            return .single(deleted.count)
        }
        return context.engine.messages.searchMessages(location: .peer(peerId: peerId, fromId: accountPeerId, tags: nil, reactions: nil, threadId: nil, minDate: nil, maxDate: nil), query: "", state: nil, limit: 100)
        |> take(1)
        |> mapToSignal { result, _ -> Signal<Int, NoError> in
            let ids = result.messages.map(\.id).filter { $0.peerId == peerId && !deleted.contains($0) }
            if ids.isEmpty {
                return .single(deleted.count)
            }
            return (context.engine.messages.deleteMessagesInteractively(messageIds: ids, type: .forEveryone)
            |> mapToSignal { _ -> Signal<Int, NoError> in
                return .complete()
            })
            |> then(step(deleted: deleted.union(ids), iteration: iteration + 1))
        }
    }
    return step(deleted: Set(), iteration: 0)
}
