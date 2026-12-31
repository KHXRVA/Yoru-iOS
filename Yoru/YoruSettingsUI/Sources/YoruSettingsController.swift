import Foundation
import UIKit
import UserNotifications
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import SGSettingsUI
import YoruPeerMenu
import YoruSettings

public func yoruSettingsController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { _ in "Yoru" }, rows: { rows in
        let page = rows.page
        let ghost = YoruGhostSettings.current(accountId: context.account.peerId.toInt64())
        rows.group()
        rows.toggle("ghost.enable", ghost.isGhostModeActive) { yoruSetGhostMode($0, context: context) }
        rows.group()
        rows.link("ghost.settings") { page.push(yoruGhostController(context: context)) }
        rows.link("saving") { page.push(yoruSavingController(context: context)) }
        rows.link("media") { page.push(yoruMediaController(context: context)) }
        rows.link("filters") { page.push(yoruFiltersController(context: context)) }
        rows.group()
        rows.link("appearance") { page.push(yoruAppearanceController(context: context)) }
        rows.link("plugins") { page.push(yoruPluginsController(context: context)) }
        rows.link("general") { page.push(yoruGeneralController(context: context)) }
        rows.link("more") { page.push(sgSettingsController(context: context)) }
        rows.group()
        rows.link("channel", label: "@YoruGram") {
            context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: "https://t.me/YoruGram", forceExternal: false, presentationData: page.presentationData, navigationController: page.viewController?.navigationController as? NavigationController, dismissInput: {})
        }
    })
}

private func yoruGhostController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("ghost", $0) }, rows: { rows in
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
    })
}

private func yoruSavingController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("saving", $0) }, rows: { rows in
        let save = YoruSaveSettings.shared
        let deleted = YoruDeletedSettings.shared
        rows.group()
        rows.toggle("saving.deleted", save.saveDeletedMessages) { save.saveDeletedMessages = $0 }
        rows.toggle("saving.channels", save.saveInChannels, enabled: save.saveDeletedMessages) { save.saveInChannels = $0 }
        rows.toggle("saving.comments", save.saveInComments, enabled: save.saveDeletedMessages) { save.saveInComments = $0 }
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
    })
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

private func yoruAppearanceController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("appearance", $0) }, rows: { rows in
        let refilter = { YoruFilters.shared.notify() }
        rows.group("appearance.reactions")
        rows.flag(.hideChannelReactions, changed: refilter)
        rows.flag(.hideGroupReactions, changed: refilter)
        rows.flag(.hidePrivateReactions, changed: refilter)
        rows.group("appearance.pinned")
        rows.flag(.pinnedReactionsInChats)
        rows.flag(.pinnedReactionsInChannels)
        rows.link("pinned.chats", label: YoruPinnedReactions.shared.emojis(isChannel: false).joined()) { rows.page.push(yoruPinnedReactionsController(context: context, isChannel: false)) }
        rows.link("pinned.channels", label: YoruPinnedReactions.shared.emojis(isChannel: true).joined()) { rows.page.push(yoruPinnedReactionsController(context: context, isChannel: true)) }
        rows.notice("pinned.note")
        rows.group("appearance.chat")
        rows.flag(.disableCustomBackgrounds)
        rows.flag(.simpleReplies)
        rows.flag(.hideShareButton)
        rows.flag(.hidePremiumStatuses)
        rows.flag(.disableGreeting)
        rows.flag(.filterZalgo, changed: refilter)
        rows.group("appearance.lists")
        rows.flag(.hideSimilarChannels)
        rows.flag(.hideFolderCounters)
        rows.flag(.hideBadge)
    })
}

private func yoruPinnedReactionsController(context: AccountContext, isChannel: Bool) -> ViewController {
    return yoruPageController(context: context, title: { yoruText(isChannel ? "pinned.channels" : "pinned.chats", $0) }, rows: { rows in
        rows.group()
        rows.input(YoruPinnedReactions.shared.emojis(isChannel: isChannel).joined(), placeholder: "pinned.placeholder") { text in
            YoruPinnedReactions.shared.setText(text, isChannel: isChannel)
        }
        rows.notice("pinned.edit.note")
    })
}

private func yoruGeneralController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("general", $0) }, rows: { rows in
        let general = YoruGeneralSettings.shared
        rows.group()
        rows.flag(.streamerMode, changed: { NotificationCenter.default.post(name: yoruStreamerModeDidChangeNotification, object: nil) })
        rows.notice("flag.streamerMode.note")
        rows.group()
        rows.flag(.backgroundNotifications, changed: { [weak page = rows.page] in yoruCheckNotificationAccess(context: context, page: page) })
        rows.notice("flag.backgroundNotifications.note")
        rows.group()
        rows.toggle("general.ads", general.disableAds) { general.disableAds = $0 }
        rows.toggle("general.links", general.disableLinkWarning) { general.disableLinkWarning = $0 }
        rows.notice("general.links.note")
        rows.flag(.unlimitedRecentStickers)
        rows.flag(.onlyOwnStickers)
        rows.notice("flag.onlyOwnStickers.note")
        rows.group()
        rows.flag(.improveLinks)
        rows.notice("flag.improveLinks.note")
        rows.group("general.quality")
        let bitrates = YoruGeneralSettings.voiceBitrates
        rows.choice("voice.quality", titles: bitrates.map { rows.text("voice.quality.\($0)") }, selected: bitrates.firstIndex(of: general.voiceBitrate) ?? bitrates.count - 1) { general.voiceBitrate = bitrates[$0] }
        let sizes = YoruGeneralSettings.roundVideoSizes
        rows.choice("round.size", titles: sizes.map { "\($0)%" }, selected: sizes.firstIndex(of: general.roundVideoSize) ?? 2) { general.roundVideoSize = sizes[$0] }
        rows.group("general.confirm")
        for kind in YoruSendKind.allCases {
            rows.toggle("confirm.\(kind.rawValue)", general.confirms(kind)) { general.setConfirms($0, kind) }
        }
        rows.notice("confirm.note")
        rows.group("general.forward")
        rows.toggle("general.restricted", !YoruFlag.keepRestrictions.isOn) { YoruFlag.keepRestrictions.set(!$0) }
        rows.flag(.hideReplyOnForward)
        rows.notice("general.restricted.note")
        rows.group("general.bots")
        rows.flag(.disableBotWidgets)
        rows.flag(.webAppsAsAndroid)
        rows.notice("flag.webAppsAsAndroid.note")
        rows.group("general.hide")
        rows.flag(.hideDictation)
        rows.flag(.hideGiftButton)
        rows.flag(.hideCommandsButton)
        rows.flag(.hideAutoDeleteButton)
        rows.flag(.hideAIButton)
        rows.group()
        rows.flag(.localPremium)
        rows.notice("flag.localPremium.note")
    })
}

private func yoruCheckNotificationAccess(context: AccountContext, page: YoruPage?) {
    if !YoruFlag.backgroundNotifications.isOn {
        return
    }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound], completionHandler: { isGranted, _ in
        DispatchQueue.main.async {
            guard !isGranted, let page else {
                return
            }
            page.confirm(yoruText("notify.denied", page.lang), actionTitle: yoruText("notify.denied.open", page.lang), isDestructive: false) {
                context.sharedContext.applicationBindings.openSettings()
            }
        }
    })
}
