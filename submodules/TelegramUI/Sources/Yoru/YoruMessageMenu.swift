import Foundation
import UIKit
import ImageIO
import Display
import TelegramCore
import LocalizedPeerData
import TelegramPresentationData
import AccountContext
import ContextUI
import PresentationDataUtils
import TelegramStringFormatting
import ChatControllerInteraction
import ChatPresentationInterfaceState
import AppBundle
import YoruSettings
import YoruSettingsUI
import YoruShot
import YoruPlugins
import SwiftSignalKit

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
    if message.flags.contains(.Incoming), message.yoruDeletedDate == nil, yoruIsReadStateHidden(accountPeerId: context.account.peerId, peerId: message.id.peerId) {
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

func yoruMessageSubmenuItems(context: AccountContext, controllerInteraction: ChatControllerInteraction, interfaceInteraction: ChatPanelInterfaceInteraction, chatPresentationInterfaceState: ChatPresentationInterfaceState, messages: [EngineRawMessage]) -> [ContextMenuItem] {
    guard let message = messages.first, message.id.namespace == Namespaces.Message.Cloud else {
        return []
    }
    let lang = chatPresentationInterfaceState.strings.baseLanguageCode
    let action: (String, String, @escaping () -> Void) -> ContextMenuItem = { key, iconName, perform in
        return .action(ContextMenuActionItem(text: yoruText(key, lang), icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/\(iconName)"), color: theme.actionSheet.primaryTextColor)
        }, action: { c, f in
            if let c {
                c.dismiss(completion: {
                    perform()
                })
            } else {
                f(.default)
                perform()
            }
        }))
    }
    let rootController: () -> UIViewController? = {
        return controllerInteraction.navigationController()?.view.window?.rootViewController
    }
    let peer = message.peers[message.id.peerId]
    var isGroup = peer is TelegramGroup
    if let channel = peer as? TelegramChannel, case .group = channel.info {
        isGroup = true
    }
    let isProtected = message.isCopyProtected() || chatPresentationInterfaceState.copyProtectionEnabled

    var items: [ContextMenuItem] = []
    items.append(action("menu.details", "Info", {
        guard let controller = rootController() else {
            return
        }
        let details = YoruMessageDetailsController(lang: lang, rows: yoruMessageDetails(context: context, message, strings: chatPresentationInterfaceState.strings, dateTimeFormat: chatPresentationInterfaceState.dateTimeFormat, lang: lang))
        let navigationController = UINavigationController(rootViewController: details)
        navigationController.overrideUserInterfaceStyle = chatPresentationInterfaceState.theme.overallDarkAppearance ? .dark : .light
        controller.present(navigationController, animated: true)
    }))
    if !isProtected {
        items.append(action("menu.shot", "Image", {
            if let controller = rootController() {
                yoruPresentMessageShot(context: context, messageIds: messages.map { $0.id }, theme: chatPresentationInterfaceState.theme, wallpaper: chatPresentationInterfaceState.chatWallpaper, from: controller)
            }
        }))
    }
    if isGroup, let author = message.author, author.id != message.id.peerId {
        items.append(action("menu.author", "Search", {
            interfaceInteraction.beginMessageSearch(.member(author), "")
        }))
    }
    if !isProtected {
        items.append(action("menu.log", "Copy", {
            UIPasteboard.general.string = yoruChatLog(messages, strings: chatPresentationInterfaceState.strings)
        }))
    }
    if let file = message.media.first(where: { $0 is TelegramMediaFile }) as? TelegramMediaFile, let fileName = file.fileName, fileName.lowercased().hasSuffix(".js"), let path = context.engine.resources.completedResourcePath(id: EngineMediaResource.Id(file.resource.id)), let source = try? String(contentsOfFile: path, encoding: .utf8), YoruPluginInfo(source: source) != nil {
        items.append(action("plugins.installThis", "Download", {
            yoruInstallPlugin(context: context, source: source, present: { controller in
                context.sharedContext.mainWindow?.present(controller, on: .root)
            })
        }))
    }
    let pluginMessage = YoruIncomingMessage(message)
    for item in YoruPluginManager.shared.menuItems() {
        items.append(.action(ContextMenuActionItem(text: item.title, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Bots"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            f(.default)
            YoruPluginManager.shared.press(menuItem: item, message: pluginMessage)
        })))
    }
    items.append(action("menu.hide", "Eye", {
        for message in messages {
            YoruFilters.shared.hide(messageKey: yoruMessageKey(message.id))
        }
    }))
    if YoruFlag.filtersEnabled.isOn, !message.text.isEmpty {
        items.append(action("menu.filter", "Settings", {
            let filter = YoruFilter(text: NSRegularExpression.escapedPattern(for: message.text))
            controllerInteraction.navigationController()?.pushViewController(yoruFilterEditController(context: context, filter: filter, isNew: true))
        }))
    }
    if let author = message.author, author.id != context.account.peerId, author.id != message.id.peerId {
        let dialogId = yoruDialogId(author.id)
        let isBanned = YoruFilters.shared.isShadowBanned(dialogId)
        items.append(action(isBanned ? "menu.unshadow" : "menu.shadow", isBanned ? "User" : "Ban", {
            if !isBanned && !YoruFlag.filtersEnabled.isOn {
                YoruFlag.filtersEnabled.set(true)
            }
            YoruFilters.shared.setShadowBanned(!isBanned, dialogId)
        }))
    }
    return items
}

private func yoruChatLog(_ messages: [EngineRawMessage], strings: PresentationStrings) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "dd.MM.yyyy HH:mm:ss"
    let lines = messages.map { message -> String in
        let name = message.author.flatMap { EnginePeer($0).displayTitle(strings: strings, displayOrder: .firstLast) } ?? ""
        let date = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))
        return "\(name), [\(date)]\n\(message.text)"
    }
    return lines.joined(separator: "\n\n")
}

private func yoruImageLocation(path: String) -> String? {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil), let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any], let gps = properties[kCGImagePropertyGPSDictionary as String] as? [String: Any], let latitude = gps[kCGImagePropertyGPSLatitude as String] as? Double, let longitude = gps[kCGImagePropertyGPSLongitude as String] as? Double, latitude != 0.0 || longitude != 0.0 else {
        return nil
    }
    let isSouth = gps[kCGImagePropertyGPSLatitudeRef as String] as? String == "S"
    let isWest = gps[kCGImagePropertyGPSLongitudeRef as String] as? String == "W"
    return String(format: "%.6f, %.6f", isSouth ? -latitude : latitude, isWest ? -longitude : longitude)
}

private func yoruMediaOrigin(context: AccountContext, resource: TelegramMediaResource, parse: (Data) -> String?) -> (platform: String?, path: String)? {
    guard let path = context.engine.resources.completedResourcePath(id: EngineMediaResource.Id(resource.id)), let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) else {
        return nil
    }
    return (parse(data), path)
}

private func yoruMessageDetails(context: AccountContext, _ message: EngineRawMessage, strings: PresentationStrings, dateTimeFormat: PresentationDateTimeFormat, lang: String) -> [(String, String)] {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .medium
    let date: (Int32) -> String = { formatter.string(from: Date(timeIntervalSince1970: TimeInterval($0))) }
    var rows: [(String, String)] = [("details.id", "\(message.id.id)"), ("details.date", date(message.timestamp))]
    if let author = message.author {
        rows.append(("details.author", "\(EnginePeer(author).displayTitle(strings: strings, displayOrder: .firstLast)) (\(author.id.id._internalGetInt64Value()))"))
    }
    for attribute in message.attributes {
        if let attribute = attribute as? EditedMessageAttribute, !attribute.isHidden, attribute.date != 0 {
            rows.append(("details.edited", date(attribute.date)))
        } else if let attribute = attribute as? ViewCountMessageAttribute {
            rows.append(("details.views", "\(attribute.count)"))
        } else if let attribute = attribute as? ForwardCountMessageAttribute {
            rows.append(("details.forwards", "\(attribute.count)"))
        }
    }
    if let deleted = message.yoruDeletedDate {
        rows.append(("menu.deleted", date(deleted)))
    }
    for media in message.effectiveMedia {
        if let file = media as? TelegramMediaFile {
            if let name = file.fileName {
                rows.append(("details.name", name))
            }
            rows.append(("details.mime", file.mimeType))
            if let size = file.size {
                rows.append(("details.size", dataSizeString(size, formatting: DataSizeStringFormatting(strings: strings, decimalSeparator: dateTimeFormat.decimalSeparator))))
            }
            if let dimensions = file.dimensions {
                rows.append(("details.resolution", "\(dimensions.width) \u{00D7} \(dimensions.height)"))
            }
            if let duration = file.duration {
                rows.append(("details.duration", String(format: "%.1f", duration)))
                if let size = file.size, duration > 0.0 {
                    rows.append(("details.bitrate", "\(Int(Double(size) * 8.0 / duration / 1000.0)) kbps"))
                }
            }
            var parse: ((Data) -> String?)?
            if file.isVoice {
                parse = yoruVoiceOrigin
            } else if file.isInstantVideo {
                parse = yoruRoundVideoOrigin
            } else if file.mimeType.hasPrefix("image/"), !file.isSticker {
                parse = yoruPhotoOrigin
            }
            if let parse, let origin = yoruMediaOrigin(context: context, resource: file.resource, parse: parse) {
                if let platform = origin.platform {
                    rows.append(("details.platform", platform))
                }
                if file.mimeType.hasPrefix("image/"), let location = yoruImageLocation(path: origin.path) {
                    rows.append(("details.location", location))
                }
            }
            if let resource = file.resource as? CloudDocumentMediaResource {
                rows.append(("details.dc", "\(resource.datacenterId)"))
            }
        } else if let image = media as? TelegramMediaImage, let representation = largestImageRepresentation(image.representations) {
            rows.append(("details.resolution", "\(representation.dimensions.width) \u{00D7} \(representation.dimensions.height)"))
            if let platform = yoruMediaOrigin(context: context, resource: representation.resource, parse: yoruPhotoOrigin)?.platform {
                rows.append(("details.platform", platform))
            }
            if let resource = representation.resource as? CloudPhotoSizeMediaResource {
                rows.append(("details.dc", "\(resource.datacenterId)"))
            }
        }
    }
    return rows.map { (yoruText($0.0, lang), $0.1) }
}

private final class YoruMessageDetailsController: UITableViewController {
    private let lang: String
    private let rows: [(String, String)]

    init(lang: String, rows: [(String, String)]) {
        self.lang = lang
        self.rows = rows
        super.init(style: .insetGrouped)
        self.title = yoruText("menu.details", lang)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.donePressed))
    }

    @objc private func donePressed() {
        self.dismiss(animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.rows.count
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return yoruText("details.copy", self.lang)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        var content = UIListContentConfiguration.subtitleCell()
        content.text = self.rows[indexPath.row].1
        content.secondaryText = self.rows[indexPath.row].0
        content.textProperties.numberOfLines = 0
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        UIPasteboard.general.string = self.rows[indexPath.row].1
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        tableView.deselectRow(at: indexPath, animated: true)
    }
}
