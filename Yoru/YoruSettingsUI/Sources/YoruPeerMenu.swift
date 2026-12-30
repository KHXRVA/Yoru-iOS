import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import YoruSettings

private func yoruIcon(_ name: String, destructive: Bool = false) -> (PresentationTheme) -> UIImage? {
    return { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/\(name)"), color: destructive ? theme.contextMenu.destructiveColor : theme.contextMenu.primaryColor)
    }
}

private func yoruBackItem(_ presentationData: PresentationData) -> ContextMenuItem {
    return .action(ContextMenuActionItem(text: presentationData.strings.Common_Back, icon: yoruIcon("Back"), iconPosition: .left, action: { c, _ in
        c?.popItems()
    }))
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
    if peer.id == context.account.peerId {
        return nil
    }
    switch peer.id.namespace {
    case Namespaces.Peer.CloudUser, Namespaces.Peer.CloudGroup, Namespaces.Peer.CloudChannel:
        break
    default:
        return nil
    }
    var isGroup = false
    if case .legacyGroup = peer {
        isGroup = true
    } else if case let .channel(channel) = peer, case .group = channel.info {
        isGroup = true
    }
    return .action(ContextMenuActionItem(text: "Yoru", icon: { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "YoruContextMenu"), color: theme.contextMenu.primaryColor)
    }, action: { c, _ in
        c?.pushItems(items: .single(ContextController.Items(content: .list(yoruPeerMenuItems(context: context, peerId: peer.id, isGroup: isGroup, presentationData: presentationData, push: push)))))
    }))
}

private func yoruPeerMenuItems(context: AccountContext, peerId: EnginePeer.Id, isGroup: Bool, presentationData: PresentationData, push: @escaping (ViewController) -> Void) -> [ContextMenuItem] {
    let lang = presentationData.strings.baseLanguageCode
    let peerIdValue = peerId.toInt64()
    var items: [ContextMenuItem] = [yoruBackItem(presentationData), .separator]
    let rows: [(kind: YoruExclusions.Kind, key: String, icon: String)] = [
        (.read, "peer.read", "Read"),
        (.typing, "peer.typing", "Edit"),
        (.saving, "peer.saving", "Download"),
    ]
    for row in rows {
        let title: (YoruExclusions.Mode) -> String = { mode in
            switch mode {
            case .default:
                return yoruText("peer.default", lang)
            case .never:
                return yoruText(row.key + ".never", lang)
            case .always:
                return yoruText(row.key + ".always", lang)
            }
        }
        let current = YoruExclusions.shared.mode(row.kind, peerId: peerIdValue)
        items.append(.action(ContextMenuActionItem(text: yoruText(row.key, lang), textLayout: .secondLineWithValue(title(current)), icon: yoruIcon(row.icon), action: { c, _ in
            var options: [ContextMenuItem] = [yoruBackItem(presentationData), .separator]
            for mode in YoruExclusions.Mode.allCases {
                options.append(.action(ContextMenuActionItem(text: title(mode), icon: { theme in
                    return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Check"), color: mode == current ? theme.contextMenu.primaryColor : .clear)
                }, action: { _, f in
                    YoruExclusions.shared.setMode(mode, kind: row.kind, peerId: peerIdValue)
                    f(.default)
                })))
            }
            c?.pushItems(items: .single(ContextController.Items(content: .list(options))))
        })))
    }
    let isFirstOnly = YoruNotifyFirst.shared.isOn(peerId: peerIdValue)
    items.append(.action(ContextMenuActionItem(text: yoruText(isFirstOnly ? "peer.notifyAll" : "peer.notifyFirst", lang), icon: yoruIcon(isFirstOnly ? "Unmute" : "Muted"), action: { _, f in
        YoruNotifyFirst.shared.set(!isFirstOnly, peerId: peerIdValue)
        f(.default)
    })))
    items.append(.separator)
    let dialogId = yoruDialogId(peerId)
    items.append(.action(ContextMenuActionItem(text: yoruText("filters.chat", lang), icon: yoruIcon("Settings"), action: { c, f in
        let open: () -> Void = {
            push(yoruFiltersController(context: context, dialogId: dialogId))
        }
        if let c {
            c.dismiss(completion: open)
        } else {
            f(.default)
            open()
        }
    })))
    if YoruFlag.filtersEnabled.isOn || YoruFlag.hideJoinMessages.isOn {
        let isRevealed = YoruFilters.shared.isRevealed(dialogId)
        items.append(.action(ContextMenuActionItem(text: yoruText(isRevealed ? "peer.unreveal" : "peer.reveal", lang), icon: yoruIcon("Eye"), action: { _, f in
            YoruFilters.shared.setRevealed(!isRevealed, dialogId)
            f(.default)
        })))
    }
    if peerId.namespace != Namespaces.Peer.CloudGroup {
        let isBanned = YoruFilters.shared.isShadowBanned(dialogId)
        items.append(.action(ContextMenuActionItem(text: yoruText(isBanned ? "menu.unshadow" : "menu.shadow", lang), icon: yoruIcon(isBanned ? "User" : "Ban"), action: { _, f in
            if !isBanned && !YoruFlag.filtersEnabled.isOn {
                YoruFlag.filtersEnabled.set(true)
            }
            YoruFilters.shared.setShadowBanned(!isBanned, dialogId)
            f(.default)
        })))
    }
    var cleaning: [ContextMenuItem] = [yoruBackItem(presentationData), .separator]
    cleaning.append(yoruConfirmedItem(presentationData, key: "peer.reactions", icon: "Clear", action: {
        let _ = yoruRemoveMyReactions(account: context.account, peerId: peerId).start()
    }))
    if isGroup {
        cleaning.append(yoruConfirmedItem(presentationData, key: "peer.own", icon: "Delete", action: {
            let _ = yoruDeleteMyMessages(context: context, peerId: peerId).start()
        }))
    }
    cleaning.append(yoruConfirmedItem(presentationData, key: "peer.clear", icon: "ClearMessages", action: {
        let _ = yoruClearDeletedMessages(account: context.account, peerId: peerId).start()
    }))
    items.append(.action(ContextMenuActionItem(text: yoruText("peer.clean", lang), textColor: .destructive, icon: yoruIcon("ClearMessages", destructive: true), action: { c, _ in
        c?.pushItems(items: .single(ContextController.Items(content: .list(cleaning))))
    })))
    return items
}

private func yoruConfirmedItem(_ presentationData: PresentationData, key: String, icon: String, action: @escaping () -> Void) -> ContextMenuItem {
    let lang = presentationData.strings.baseLanguageCode
    return .action(ContextMenuActionItem(text: yoruText(key, lang), textColor: .destructive, icon: yoruIcon(icon, destructive: true), action: { c, _ in
        let confirmation: [ContextMenuItem] = [
            yoruBackItem(presentationData),
            .separator,
            .action(ContextMenuActionItem(text: yoruText(key + ".text", lang), textLayout: .multiline, textFont: .small, icon: { _ in
                return nil
            }, action: nil as ((ContextControllerProtocol?, @escaping (ContextMenuActionResult) -> Void) -> Void)?)),
            .action(ContextMenuActionItem(text: yoruText(key, lang), textColor: .destructive, icon: yoruIcon(icon, destructive: true), action: { _, f in
                action()
                f(.default)
            })),
        ]
        c?.pushItems(items: .single(ContextController.Items(content: .list(confirmation))))
    }))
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
