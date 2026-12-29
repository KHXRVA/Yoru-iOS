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

public func yoruPeerMenuItem(context: AccountContext, peer: EnginePeer, presentationData: PresentationData) -> ContextMenuItem? {
    if peer.id == context.account.peerId {
        return nil
    }
    switch peer.id.namespace {
    case Namespaces.Peer.CloudUser, Namespaces.Peer.CloudGroup, Namespaces.Peer.CloudChannel:
        break
    default:
        return nil
    }
    return .action(ContextMenuActionItem(text: "Yoru", icon: yoruIcon("Eye"), action: { c, _ in
        c?.pushItems(items: .single(ContextController.Items(content: .list(yoruPeerMenuItems(context: context, peerId: peer.id, presentationData: presentationData)))))
    }))
}

private func yoruPeerMenuItems(context: AccountContext, peerId: EnginePeer.Id, presentationData: PresentationData) -> [ContextMenuItem] {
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
    items.append(.separator)
    items.append(.action(ContextMenuActionItem(text: yoruText("peer.clear", lang), textColor: .destructive, icon: yoruIcon("ClearMessages", destructive: true), action: { c, _ in
        let confirmation: [ContextMenuItem] = [
            yoruBackItem(presentationData),
            .separator,
            .action(ContextMenuActionItem(text: yoruText("peer.clear.text", lang), textLayout: .multiline, textFont: .small, icon: { _ in
                return nil
            }, action: nil as ((ContextControllerProtocol?, @escaping (ContextMenuActionResult) -> Void) -> Void)?)),
            .action(ContextMenuActionItem(text: yoruText("peer.clear", lang), textColor: .destructive, icon: yoruIcon("ClearMessages", destructive: true), action: { _, f in
                let _ = yoruClearDeletedMessages(account: context.account, peerId: peerId).start()
                f(.default)
            })),
        ]
        c?.pushItems(items: .single(ContextController.Items(content: .list(confirmation))))
    })))
    return items
}
