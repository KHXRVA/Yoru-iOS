import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import YoruPeerMenu
import QrCodeUI
import YoruSettings

private struct YoruSettingsSection {
    let key: String
    let symbol: String
    let color: UInt32
    let label: String
    let rows: ((YoruRows) -> Void)?
    let open: () -> ViewController

    init(_ key: String, _ symbol: String, _ color: UInt32, label: String = "", rows: ((YoruRows) -> Void)? = nil, open: @escaping () -> ViewController) {
        self.key = key
        self.symbol = symbol
        self.color = color
        self.label = label
        self.rows = rows
        self.open = open
    }
}

public func yoruSettingsController(context: AccountContext) -> ViewController {
    let state = YoruSettingsState(context: context)
    var query = ""
    return yoruPageController(context: context, title: { _ in "Yoru" }, observes: [YoruSyncEngine.didChangeNotification, yoruSettingsStateDidChangeNotification, yoruSettingsDidChangeNotification], rows: { rows in
        rows.group()
        rows.input(query, placeholder: "settings.search") { query = $0 }
        let groups = yoruSettingsSections(context: context, state: state, lang: rows.lang)
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            yoruSettingsRootRows(context: context, groups: groups, rows: rows)
        } else {
            yoruSettingsSearchRows(text, groups: groups, rows: rows)
        }
    })
}

private func yoruSettingsRootRows(context: AccountContext, groups: [(title: String?, sections: [YoruSettingsSection])], rows: YoruRows) {
    let page = rows.page
    let ghost = YoruGhostSettings.current(accountId: context.account.peerId.toInt64())
    rows.group()
    rows.toggle("ghost.enable", ghost.isGhostModeActive) { yoruSetGhostMode($0, context: context) }
    yoruStreamerRow(rows)
    for group in groups {
        rows.group(group.title)
        for section in group.sections {
            rows.link(section.key, icon: yoruSymbolIcon(section.symbol, section.color), label: section.label) { page.push(section.open()) }
        }
    }
    rows.group()
    rows.link("channel", icon: yoruSymbolIcon("megaphone.fill", 0x34aadc), label: "@YoruGram") { page.open("YoruGram") }
}

private func yoruSettingsSearchRows(_ text: String, groups: [(title: String?, sections: [YoruSettingsSection])], rows: YoruRows) {
    let page = rows.page
    let count = rows.count
    let sections = groups.flatMap { $0.sections }
    let found = sections.filter { rows.text($0.key).localizedCaseInsensitiveContains(text) }
    if !found.isEmpty {
        rows.group()
        for section in found {
            rows.link(section.key, icon: yoruSymbolIcon(section.symbol, section.color), label: section.label) { page.push(section.open()) }
        }
    }
    rows.search(text, page: "Yoru", yoruStreamerRow)
    for section in sections {
        if let content = section.rows {
            rows.search(text, page: rows.text(section.key), content)
        }
    }
    rows.search(text, page: rows.text("chats.menu")) { yoruMessageMenuRows(rows: $0) }
    if rows.count == count {
        rows.group()
        rows.notice("settings.search.empty")
    }
}

private func yoruStreamerRow(_ rows: YoruRows) {
    rows.flag(.streamerMode, changed: { NotificationCenter.default.post(name: yoruStreamerModeDidChangeNotification, object: nil) })
    rows.notice("flag.streamerMode.note")
}

private func yoruSettingsSections(context: AccountContext, state: YoruSettingsState, lang: String) -> [(title: String?, sections: [YoruSettingsSection])] {
    let remote = YoruRemote.shared
    let offLabel = yoruText("remote.off.label", lang)
    let syncLabel = remote.isOff(.sync) ? offLabel : yoruText(YoruSyncEngine.current(accountPeerId: context.account.peerId)?.status.isOn == true ? "sync.on" : "filters.off", lang)
    func page(_ key: String, _ symbol: String, _ color: UInt32, label: String = "", observes: [Notification.Name] = [], _ rows: @escaping (YoruRows) -> Void) -> YoruSettingsSection {
        return YoruSettingsSection(key, symbol, color, label: label, rows: rows, open: {
            return yoruPageController(context: context, title: { yoruText(key, $0) }, observes: observes, rows: rows)
        })
    }
    let stateChanges = [yoruSettingsStateDidChangeNotification, yoruSettingsDidChangeNotification, YoruRemote.didChangeNotification]
    let messages: [YoruSettingsSection] = [
        page("ghost.settings", "eye.slash.fill", 0x5e5ce6) { yoruGhostRows(context: context, rows: $0) },
        page("saving", "trash.fill", 0xff3b30) { yoruSavingRows(context: context, rows: $0) },
        YoruSettingsSection("sync", "arrow.triangle.2.circlepath", 0x34c759, label: syncLabel, open: { yoruSyncController(context: context) }),
        YoruSettingsSection("filters", "line.3.horizontal.decrease.circle.fill", 0xff9500, open: { yoruFiltersController(context: context) }),
    ]
    let app: [YoruSettingsSection] = [
        page("notifications", "bell.fill", 0xff3b30, label: yoruText("notify.mode.\(YoruNotifySettings.shared.mode.rawValue).short", lang), observes: stateChanges) { yoruNotificationRows(context: context, state: state, rows: $0) },
        page("chats", "bubble.left.and.bubble.right.fill", 0x34c759, observes: [yoruSettingsDidChangeNotification]) { yoruChatRows(context: context, rows: $0) },
        page("sending", "paperplane.fill", 0x007aff) { yoruSendingRows(context: context, rows: $0) },
        page("mediaSettings", "photo.fill", 0x32ade6, observes: [yoruSettingsStateDidChangeNotification]) { yoruMediaSettingsRows(context: context, state: state, rows: $0) },
        page("stickers", "face.smiling.fill", 0xffcc00) { yoruStickerRows(context: context, rows: $0) },
        page("lists", "list.bullet", 0x5856d6, observes: [yoruSettingsStateDidChangeNotification]) { yoruListRows(context: context, state: state, rows: $0) },
        page("look", "paintbrush.fill", 0xaf52de) { yoruLookRows(context: context, rows: $0) },
        page("bots", "link", 0x8e8e93) { yoruBotRows(context: context, rows: $0) },
    ]
    let more: [YoruSettingsSection] = [
        YoruSettingsSection("plugins", "puzzlepiece.fill", 0xff2d55, label: remote.isOff(.plugins) ? offLabel : "", open: { yoruPluginsController(context: context) }),
        YoruSettingsSection("other", "heart.fill", 0xe5383b, open: { yoruOtherController(context: context) }),
    ]
    return [(title: "settings.messages", sections: messages), (title: "settings.app", sections: app), (title: nil, sections: more)]
}

private func yoruGhostRows(context: AccountContext, rows: YoruRows) {
    let ghost = YoruGhostSettings.current(accountId: context.account.peerId.toInt64())
    rows.group()
    rows.toggle("ghost.enable", ghost.isGhostModeActive) { yoruSetGhostMode($0, context: context) }
    rows.group()
    rows.toggle("ghost.read", ghost.value(.hideReadMessages)) { ghost.set(.hideReadMessages, $0) }
    rows.toggle("ghost.stories", ghost.value(.hideReadStories)) { ghost.set(.hideReadStories, $0) }
    rows.toggle("ghost.online", ghost.value(.hideOnline)) { ghost.set(.hideOnline, $0) }
    rows.toggle("ghost.typing", ghost.value(.hideTyping)) { ghost.set(.hideTyping, $0) }
    rows.toggle("ghost.offline", ghost.value(.automaticOffline)) { ghost.set(.automaticOffline, $0) }
    rows.notice("ghost.note")
    rows.group()
    rows.toggle("ghost.markRead", ghost.markReadAfterAction) { ghost.markReadAfterAction = $0 }
    rows.notice("ghost.markRead.note")
    rows.group()
    rows.toggle("ghost.schedule", ghost.value(.useScheduledMessages)) { ghost.useScheduledMessages = $0 }
    rows.notice("ghost.schedule.note")
    rows.group()
    rows.choice("ghost.silent", titles: ["ghost.silent.never", "ghost.silent.ghost", "ghost.silent.always"].map { rows.text($0) }, selected: ghost.sendWithoutSound.rawValue) { index in
        ghost.sendWithoutSound = YoruGhostSettings.SendWithoutSound(rawValue: index) ?? .never
    }
    rows.group()
    rows.flag(.suggestGhostForStories)
    rows.flag(.ghostByFocus)
    rows.notice("flag.ghostByFocus.note")
    rows.group()
    rows.flag(.ghostPerAccount, changed: { [weak page = rows.page] in page?.refresh() })
    rows.notice("flag.ghostPerAccount.note")
}

private func yoruSavingRows(context: AccountContext, rows: YoruRows) {
    let save = YoruSaveSettings.shared
    let deleted = YoruDeletedSettings.shared
    rows.group()
    rows.toggle("saving.deleted", save.saveDeletedMessages) { save.saveDeletedMessages = $0 }
    rows.toggle("saving.channels", save.saveInChannels, enabled: save.saveDeletedMessages) { save.saveInChannels = $0 }
    rows.toggle("saving.comments", save.saveInComments, enabled: save.saveDeletedMessages) { save.saveInComments = $0 }
    rows.link("media") { rows.page.push(yoruMediaController(context: context)) }
    rows.group()
    rows.toggle("saving.edits", save.saveMessagesHistory) { save.saveMessagesHistory = $0 }
    rows.toggle("saving.bots", save.saveForBots, enabled: save.saveDeletedMessages || save.saveMessagesHistory) { save.saveForBots = $0 }
    rows.toggle("saving.readDate", save.saveReadDate) { save.saveReadDate = $0 }
    rows.toggle("saving.lastSeen", save.saveLocalOnline) { save.saveLocalOnline = $0 }
    rows.group()
    rows.flag(.keepOneTimeMedia)
    rows.notice("flag.keepOneTimeMedia.note")
    rows.group()
    rows.choice("saving.mark", titles: YoruDeletedSettings.marks.map { $0.isEmpty ? rows.text("saving.mark.none") : $0 }, selected: deleted.markIndex) { deleted.markIndex = $0 }
    rows.choice("saving.edited", titles: [rows.text("saving.edited.default"), "\u{270E}", rows.text("saving.mark.none")], selected: deleted.editedMarkIndex) { deleted.editedMarkIndex = $0 }
    rows.toggle("saving.transparent", deleted.isTransparent) { deleted.isTransparent = $0 }
}

private func yoruMediaController(context: AccountContext) -> ViewController {
    let storage = context.engine.resources.yoruDeletedMedia()
    var usage: (count: Int, size: Int64) = (0, 0)
    var reloadUsage: () -> Void = {}
    return yoruPageController(context: context, title: { yoruText("media", $0) }, setup: { page in
        reloadUsage = { [weak page] in
            let _ = (storage.usage()
            |> deliverOnMainQueue).start(next: { value in
                usage = value
                page?.refresh()
            })
        }
        reloadUsage()
    }, rows: { rows in
        let save = YoruSaveSettings.shared
        let deleted = YoruDeletedSettings.shared
        rows.group("media.kinds")
        for kind in YoruMediaKind.allCases {
            rows.toggle("media.\(kind.rawValue)", deleted.saves(kind), enabled: save.saveDeletedMessages) { deleted.setSaves($0, kind) }
        }
        rows.notice("media.note")
        rows.group("media.storage")
        let formatting = DataSizeStringFormatting(presentationData: rows.presentationData)
        let limits = YoruDeletedSettings.limits
        let limitTitles = limits.map { limit -> String in
            if limit == 0 {
                return rows.text("media.limit.none")
            }
            let size = Int64(limit) * 1024 * 1024
            return dataSizeString(size, formatting: formatting)
        }
        rows.choice("media.limit", titles: limitTitles, selected: limits.firstIndex(of: deleted.limitMegabytes) ?? 0) { index in
            deleted.limitMegabytes = limits[index]
            storage.applySettings()
            reloadUsage()
        }
        let days = YoruDeletedSettings.days
        rows.choice("media.days", titles: days.map { rows.text("media.days.\($0)") }, selected: days.firstIndex(of: deleted.keepDays) ?? 0) { index in
            deleted.keepDays = days[index]
            storage.applySettings()
            reloadUsage()
        }
        if usage.count > 0 {
            rows.group()
            rows.button("media.clear", suffix: " (\(dataSizeString(usage.size, formatting: formatting)))", destructive: true) {
                storage.removeAll()
                reloadUsage()
            }
        }
    })
}

private let yoruWallets: [(name: String, address: String)] = [
    ("Tron", "TAMaimjaJ2zCqCwhcCjxF6vqQ71PrTjduu"),
    ("Bitcoin", "1G7tk7sLLJGhbPt1LMVWduNKLieERKvJEZ"),
    ("Litecoin", "LXHGtgx7NuVHmdGYcPuueFg3J7aPQTr2k5"),
]

private func yoruOtherController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("other", $0) }, rows: { rows in
        let page = rows.page
        rows.group("other.support")
        for wallet in yoruWallets {
            let icon = "YoruCoin" + wallet.name
            rows.link(id: wallet.name, icon: icon, title: wallet.name, label: String(wallet.address.prefix(5)) + "\u{2026}" + String(wallet.address.suffix(5))) { [weak page] in
                guard let page else {
                    return
                }
                page.viewController?.present(QrCodeScreen(context: context, subject: .address(title: wallet.name, value: wallet.address, icon: icon, copyTitle: yoruText("other.copy", page.lang), copiedText: yoruText("other.copied", page.lang))), in: .window(.root))
            }
        }
        rows.button("other.badge") { page.open(YoruRemote.shared.support + "?start=badge_ios") }
        rows.notice("other.support.note")
        rows.group()
        rows.link("other.contact", label: "@" + YoruRemote.shared.support) { page.open(YoruRemote.shared.support + "?start=ask_ios") }
        rows.group()
        rows.button("other.reset", destructive: true) {
            page.confirm(yoruText("other.reset.text", page.lang), actionTitle: yoruText("other.reset.action", page.lang)) {
                yoruResetSettings()
                NotificationCenter.default.post(name: yoruStreamerModeDidChangeNotification, object: nil)
                YoruFilters.shared.notify()
            }
        }
        rows.notice("other.reset.note")
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        rows.group()
        rows.note("\(rows.text("other.version")) \(version) (\(YoruRemote.shared.build))")
    })
}
