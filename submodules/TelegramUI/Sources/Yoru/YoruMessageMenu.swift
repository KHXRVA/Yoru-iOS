import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import ChatControllerInteraction
import ChatPresentationInterfaceState
import AppBundle
import YoruSettings
import YoruSettingsUI

func yoruMessageMenuItems(context: AccountContext, controllerInteraction: ChatControllerInteraction, chatPresentationInterfaceState: ChatPresentationInterfaceState, message: EngineRawMessage) -> [ContextMenuItem] {
    if message.id.namespace != Namespaces.Message.Cloud {
        return []
    }
    let lang = chatPresentationInterfaceState.strings.baseLanguageCode
    let icon: (String) -> (PresentationTheme) -> UIImage? = { name in
        return { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/\(name)"), color: theme.actionSheet.primaryTextColor)
        }
    }
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .medium
    let dateItem: (String, Int32, String) -> ContextMenuItem = { key, date, iconName in
        let text = "\(yoruText(key, lang)): \(formatter.string(from: Date(timeIntervalSince1970: TimeInterval(date))))"
        return .action(ContextMenuActionItem(text: text, textFont: .small, icon: icon(iconName), action: { _, f in
            f(.default)
        }))
    }

    var items: [ContextMenuItem] = []
    if message.flags.contains(.Incoming), message.yoruDeletedDate == nil, yoruIsReadStateHidden(peerId: message.id.peerId) {
        items.append(.action(ContextMenuActionItem(text: yoruText("menu.readChat", lang), icon: icon("Read"), action: { _, f in
            yoruReadHistoryOnServer(account: context.account, peerId: message.id.peerId)
            f(.default)
        })))
    }
    let history = message.yoruEditHistory
    if !history.isEmpty {
        items.append(.action(ContextMenuActionItem(text: yoruText("menu.history", lang), icon: icon("Edit"), action: { _, f in
            f(.default)
            guard let rootController = controllerInteraction.navigationController()?.view.window?.rootViewController else {
                return
            }
            let currentDate = (message.attributes.first(where: { $0 is EditedMessageAttribute }) as? EditedMessageAttribute)?.date ?? message.timestamp
            var versions = history.map { YoruEditHistoryController.Version(date: $0.date, text: $0.text) }
            versions.append(YoruEditHistoryController.Version(date: currentDate, text: message.text))
            let controller = YoruEditHistoryController(lang: lang, copyTitle: chatPresentationInterfaceState.strings.Conversation_ContextMenuCopy, versions: versions.reversed())
            let navigationController = UINavigationController(rootViewController: controller)
            navigationController.overrideUserInterfaceStyle = chatPresentationInterfaceState.theme.overallDarkAppearance ? .dark : .light
            rootController.present(navigationController, animated: true)
        })))
    }
    if let date = message.yoruDeletedDate {
        items.append(dateItem("menu.deleted", date, "Delete"))
    }
    if !message.flags.contains(.Incoming), message.id.peerId.namespace == Namespaces.Peer.CloudUser, let date = YoruReadDates.shared.readDate(messageId: message.id) {
        items.append(dateItem("menu.read", date, "Read"))
    }
    return items
}
