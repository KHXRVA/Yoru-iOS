import Foundation
import UIKit
import UserNotifications
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext
import UndoUI
import PeerAllowedReactionsScreen
import SpeechToTextSettingsScreen
import ChatInputDictation
import SGSimpleSettings
import SGStrings
import YoruSettings

func yoruNotificationRows(context: AccountContext, state: YoruSettingsState, rows: YoruRows) {
    let page = rows.page
    let settings = YoruNotifySettings.shared
    let options = SGSimpleSettings.shared
    if !state.areNotificationsAllowed {
        rows.group()
        rows.button("notify.allow") { context.sharedContext.applicationBindings.openSettings() }
        rows.notice("notify.allow.note")
    }
    rows.group("notify.method")
    rows.choice("notify.mode", titles: YoruNotifySettings.Mode.allCases.map { rows.text("notify.mode.\($0.rawValue)") }, selected: YoruNotifySettings.Mode.allCases.firstIndex(of: settings.mode) ?? 0) { index in
        settings.mode = YoruNotifySettings.Mode.allCases[index]
        yoruRequestNotificationAccess(context: context, page: page)
    }
    rows.notice("notify.mode.\(settings.mode.rawValue).note")
    rows.remote(.background)
    switch settings.mode {
    case .connection:
        rows.group()
        rows.toggle("notify.reminder", settings.remindsWhenClosed) { settings.remindsWhenClosed = $0 }
        rows.notice("notify.reminder.note")
        rows.group("notify.revive")
        rows.link("notify.revive.automation") { page.push(yoruAutomationController(context: context)) }
        rows.toggle("notify.location", settings.usesLocation) { value in
            settings.usesLocation = value
            if value && !state.isLocationAllowed && !state.askForLocation() {
                context.sharedContext.applicationBindings.openSettings()
            }
        }
        if settings.usesLocation && !state.isLocationAllowed {
            rows.button("notify.location.allow") {
                if !state.askForLocation() {
                    context.sharedContext.applicationBindings.openSettings()
                }
            }
        }
        rows.notice("notify.location.note")
    case .bark:
        rows.group("notify.bark")
        if let address = settings.bark {
            rows.button("notify.bark.test") { yoruTestBark(address, page: page) }
            rows.button("notify.bark.off", destructive: true) { settings.setBark(nil, lang: page.lang) }
            rows.notice(settings.isRejected ? "notify.bark.rejected" : "notify.bark.on")
        } else {
            rows.button("notify.bark.install") { context.sharedContext.applicationBindings.openUrl("https://apps.apple.com/app/id1403753865") }
            rows.button("notify.bark.paste") {
                guard let address = YoruBarkAddress(text: UIPasteboard.general.string ?? "") else {
                    page.alert(yoruText("notify.bark.wrong", page.lang))
                    return
                }
                settings.setBark(address, lang: page.lang)
            }
            rows.notice("notify.bark.note")
        }
    case .web:
        rows.group("notify.web")
        if let relay = YoruRemote.shared.pushRelay {
            let connect = {
                settings.beginPairing()
                context.sharedContext.applicationBindings.openUrl(relay + "/")
            }
            if settings.subscription == nil {
                rows.button("notify.web.connect") { connect() }
                rows.notice("notify.web.connect.note")
            } else {
                rows.button("notify.web.again") { connect() }
                rows.button("notify.web.off", destructive: true) { settings.setSubscription(nil) }
                rows.notice(settings.isRejected ? "notify.web.rejected" : "notify.web.on")
            }
        } else {
            rows.notice("notify.web.unavailable")
        }
    case .system:
        break
    }
    rows.group("notify.look")
    rows.toggle("app.hideAccountInNotifications", options.hideAccountInNotifications) { value in
        options.hideAccountInNotifications = value
        options.synchronizeShared()
    }
    rows.flag(.hideBadge)
}

private func yoruRequestNotificationAccess(context: AccountContext, page: YoruPage) {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound], completionHandler: { isGranted, _ in
        DispatchQueue.main.async {
            if isGranted {
                return
            }
            page.confirm(yoruText("notify.denied", page.lang), actionTitle: yoruText("notify.denied.open", page.lang), isDestructive: false) {
                context.sharedContext.applicationBindings.openSettings()
            }
        }
    })
}

private func yoruTestBark(_ address: YoruBarkAddress, page: YoruPage) {
    guard let url = URL(string: address.link(title: "Yoru", text: yoruText("notify.bark.testText", page.lang))) else {
        return
    }
    URLSession.shared.dataTask(with: url, completionHandler: { _, response, _ in
        let isSent = (response as? HTTPURLResponse)?.statusCode == 200
        DispatchQueue.main.async {
            if !isSent {
                page.alert(yoruText("notify.bark.failed", page.lang))
            }
        }
    }).resume()
}

private func yoruAutomationController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("notify.revive.automation", $0) }, rows: { rows in
        rows.group()
        rows.notice("notify.automation.about")
        for step in 1 ... 4 {
            rows.group()
            rows.note("\(step). " + rows.text("notify.automation.step\(step)"))
        }
        rows.group()
        rows.button("notify.automation.open") { context.sharedContext.applicationBindings.openUrl("shortcuts://") }
    })
}

func yoruChatRows(context: AccountContext, rows: YoruRows) {
    let page = rows.page
    let options = SGSimpleSettings.shared
    let refilter = { YoruFilters.shared.notify() }
    rows.group("chats.messages")
    rows.flag(.improveLinks)
    rows.notice("flag.improveLinks.note")
    rows.flag(.showForwardsCount)
    rows.toggle("app.seconds", options.secondsInMessages) { options.secondsInMessages = $0 }
    rows.flag(.filterZalgo, changed: refilter)
    rows.group("chats.look")
    rows.flag(.disableCustomBackgrounds)
    rows.flag(.simpleReplies)
    rows.toggle("app.widePosts", options.wideChannelPosts) { options.wideChannelPosts = $0 }
    rows.toggle("app.deletionEffect", !options.disableSnapDeletionEffect) { options.disableSnapDeletionEffect = !$0 }
    rows.flag(.disableGreeting)
    rows.flag(.hideShareButton)
    rows.toggle("app.channelPanel", !options.hideChannelBottomButton) { options.hideChannelBottomButton = !$0 }
    rows.group("chats.reactions")
    for isChannel in [false, true] {
        let reactions = YoruPinnedReactions.shared
        let label = reactions.isOn(isChannel: isChannel) ? "\(reactions.reactions(isChannel: isChannel).count)" : rows.text("filters.off")
        rows.link(isChannel ? "pinned.channels" : "pinned.chats", label: label) { yoruOpenPinnedReactions(context: context, isChannel: isChannel, page: page) }
    }
    rows.flag(.hidePrivateReactions, changed: refilter)
    rows.flag(.hideGroupReactions, changed: refilter)
    rows.flag(.hideChannelReactions, changed: refilter)
    if options.hideReactions {
        rows.toggle("app.hideReactions", true) { options.hideReactions = $0 }
    }
    rows.notice("pinned.note")
    rows.remote(.reactions)
    rows.group("chats.gestures")
    rows.toggle("app.doubleTapEdit", options.messageDoubleTapActionOutgoing == SGSimpleSettings.MessageDoubleTapAction.edit.rawValue) { value in
        options.messageDoubleTapActionOutgoing = (value ? SGSimpleSettings.MessageDoubleTapAction.edit : SGSimpleSettings.MessageDoubleTapAction.default).rawValue
    }
    rows.toggle("app.nextChannel", !options.disableScrollToNextChannel) { options.disableScrollToNextChannel = !$0 }
    rows.toggle("app.nextTopic", !options.disableScrollToNextTopic) { options.disableScrollToNextTopic = !$0 }
    rows.group("chats.translation")
    let backends = SGSimpleSettings.TranslationBackend.allCases.filter { backend -> Bool in
        if backend == .system {
            if #available(iOS 18.0, *) {
                return true
            }
            return false
        }
        return true
    }
    rows.choice("app.translator", titles: backends.map { i18n("Settings.Translation.Backend.\($0.rawValue)", rows.lang) }, selected: backends.firstIndex(where: { $0.rawValue == options.translationBackend }) ?? 0) { options.translationBackend = backends[$0].rawValue }
    rows.toggle("app.quickTranslate", options.quickTranslateButton) { options.quickTranslateButton = $0 }
    rows.link("app.translateLanguages") { page.push(context.sharedContext.makeLocalizationListController(context: context)) }
    rows.group()
    rows.link("chats.menu") { page.push(yoruMessageMenuController(context: context)) }
}

private func yoruMessageMenuController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("chats.menu", $0) }, rows: { yoruMessageMenuRows(rows: $0) })
}

func yoruMessageMenuRows(rows: YoruRows) {
    let options = SGSimpleSettings.shared
    let strings = rows.presentationData.strings
    rows.group("chats.menu.items")
    rows.toggle(id: "menu.reply", title: strings.Conversation_ContextMenuReply, options.contextShowReply) { options.contextShowReply = $0 }
    rows.toggle(id: "menu.pin", title: strings.Conversation_Pin, options.contextShowPin) { options.contextShowPin = $0 }
    rows.toggle(id: "menu.thread", title: strings.Conversation_ContextViewThread, options.contextShowMessageReplies) { options.contextShowMessageReplies = $0 }
    rows.toggle(id: "menu.files", title: strings.Conversation_SaveToFiles, options.contextShowSaveMedia) { options.contextShowSaveMedia = $0 }
    rows.toggle("app.menu.saved", options.contextShowSaveToCloud) { options.contextShowSaveToCloud = $0 }
    rows.toggle("app.menu.hideAuthor", options.contextShowHideForwardName) { options.contextShowHideForwardName = $0 }
    rows.toggle("app.menu.fromUser", options.contextShowSelectFromUser) { options.contextShowSelectFromUser = $0 }
    rows.toggle(id: "menu.ban", title: strings.Conversation_ContextMenuBan, options.contextShowRestrict) { options.contextShowRestrict = $0 }
    rows.toggle(id: "menu.report", title: strings.Conversation_ContextMenuReport, options.contextShowReport) { options.contextShowReport = $0 }
    rows.notice("chats.menu.note")
}

func yoruSendingRows(context: AccountContext, rows: YoruRows) {
    let general = YoruGeneralSettings.shared
    let options = SGSimpleSettings.shared
    rows.group("general.confirm")
    for kind in YoruSendKind.allCases {
        rows.toggle("confirm.\(kind.rawValue)", general.confirms(kind)) { general.setConfirms($0, kind) }
    }
    rows.notice("confirm.note")
    rows.group("general.forward")
    rows.toggle("general.restricted", !YoruFlag.keepRestrictions.isOn) { YoruFlag.keepRestrictions.set(!$0) }
    rows.flag(.hideReplyOnForward)
    rows.notice("general.restricted.note")
    rows.group("sending.input")
    rows.toggle("app.returnKey", options.sendWithReturnKey) { options.sendWithReturnKey = $0 }
    rows.toggle("app.recordButton", !options.hideRecordingButton) { options.hideRecordingButton = !$0 }
    rows.toggle("app.sendAs", !options.disableSendAsButton) { options.disableSendAsButton = !$0 }
    rows.group("general.hide")
    rows.flag(.hideDictation)
    rows.flag(.hideGiftButton)
    rows.flag(.hideCommandsButton)
    rows.flag(.hideAutoDeleteButton)
    rows.flag(.hideAIButton)
}

func yoruMediaSettingsRows(context: AccountContext, state: YoruSettingsState, rows: YoruRows) {
    let page = rows.page
    let general = YoruGeneralSettings.shared
    let options = SGSimpleSettings.shared
    rows.group("general.quality")
    let bitrates = YoruGeneralSettings.voiceBitrates
    rows.choice("voice.quality", titles: bitrates.map { rows.text("voice.quality.\($0)") }, selected: bitrates.firstIndex(of: general.voiceBitrate) ?? bitrates.count - 1) { general.voiceBitrate = bitrates[$0] }
    let sizes = YoruGeneralSettings.roundVideoSizes
    rows.choice("round.size", titles: sizes.map { "\($0)%" }, selected: sizes.firstIndex(of: general.roundVideoSize) ?? 2) { general.roundVideoSize = sizes[$0] }
    rows.toggle("app.rearCamera", options.startTelescopeWithRearCam) { options.startTelescopeWithRearCam = $0 }
    rows.toggle("app.builtInMic", options.forceBuiltInMic) { options.forceBuiltInMic = $0 }
    rows.notice("app.builtInMic.note")
    rows.link("app.transcription") { yoruOpenTranscription(context: context, page: page) }
    rows.group("media.photoQuality")
    rows.slider("app.photoQuality", Int32((options.photoQuality(0.6) * 100.0).rounded())) { value in
        if options.outgoingPhotoQuality != value {
            options.outgoingPhotoQuality = value
        }
    }
    rows.toggle("app.largePhotos", options.sendLargePhotos) { options.sendLargePhotos = $0 }
    rows.notice("app.largePhotos.note")
    rows.group("media.viewer")
    rows.toggle("app.combinedViewer", options.combinedMediaViewer) { options.combinedMediaViewer = $0 }
    rows.toggle("app.videoButtons", options.videoControlsInFooter) { options.videoControlsInFooter = $0 }
    rows.toggle("app.pipSwipe", options.videoPIPSwipeDirection == SGSimpleSettings.VideoPIPSwipeDirection.up.rawValue) { value in
        options.videoPIPSwipeDirection = (value ? SGSimpleSettings.VideoPIPSwipeDirection.up : SGSimpleSettings.VideoPIPSwipeDirection.none).rawValue
    }
    rows.group("media.camera")
    rows.toggle("app.galleryCamera", !options.disableGalleryCamera) { options.disableGalleryCamera = !$0 }
    rows.toggle("app.galleryPreview", !options.disableGalleryCameraPreview, enabled: !options.disableGalleryCamera) { options.disableGalleryCameraPreview = !$0 }
    rows.group("media.speed")
    rows.toggle("app.uploadBoost", options.uploadSpeedBoost) { options.uploadSpeedBoost = $0 }
    let boosts = SGSimpleSettings.DownloadSpeedBoostValues.allCases
    rows.choice("app.downloadBoost", titles: boosts.map { rows.text("app.downloadBoost.\($0.rawValue)") }, selected: boosts.firstIndex(where: { $0.rawValue == options.downloadSpeedBoost }) ?? 0) { index in
        options.downloadSpeedBoost = boosts[index].rawValue
        let isBoosted = boosts[index] != .none
        let _ = (updateNetworkSettingsInteractively(postbox: context.account.postbox, network: context.account.network, { settings in
            var settings = settings
            settings.useExperimentalDownload = isBoosted
            return settings
        })
        |> deliverOnMainQueue).start(completed: { [weak page] in
            page?.askForRestart()
        })
    }
    rows.notice("app.downloadBoost.note")
    rows.group("media.calls")
    rows.toggle("app.confirmCalls", options.confirmCalls) { options.confirmCalls = $0 }
    rows.toggle("app.callsTcp", state.experimental.enableVoipTcp) { value in
        yoruUpdateExperimental(context: context) { $0.enableVoipTcp = value }
    }
    rows.notice("app.callsTcp.note")
}

private func yoruOpenTranscription(context: AccountContext, page: YoruPage) {
    if ChatInputDictationModels.sgOffersLocalMessageTranscription(context: context) {
        page.push(SpeechToTextSettingsScreen(context: context))
    } else {
        context.engine.messages.requestTranscriptionModelsRefresh()
        page.alert(i18n("Settings.Transcription.Unavailable", page.lang))
    }
}

private func yoruUpdateExperimental(context: AccountContext, _ update: @escaping (inout ExperimentalUISettings) -> Void) {
    let _ = updateExperimentalUISettingsInteractively(accountManager: context.sharedContext.accountManager, { settings in
        var settings = settings
        update(&settings)
        return settings
    }).start()
}

func yoruStickerRows(context: AccountContext, rows: YoruRows) {
    let options = SGSimpleSettings.shared
    rows.group("stickers.size")
    rows.slider("app.stickerSize", options.stickerSize) { value in
        if options.stickerSize != value {
            options.stickerSize = value
        }
    }
    rows.toggle("app.stickerTime", options.stickerTimestamp) { options.stickerTimestamp = $0 }
    rows.group("stickers.panel")
    rows.flag(.onlyOwnStickers)
    rows.flag(.unlimitedRecentStickers)
    rows.toggle("app.emojiTab", options.forceEmojiTab) { options.forceEmojiTab = $0 }
    rows.toggle("app.plainEmojiFirst", options.defaultEmojisFirst) { options.defaultEmojisFirst = $0 }
    rows.notice("flag.onlyOwnStickers.note")
}

func yoruListRows(context: AccountContext, state: YoruSettingsState, rows: YoruRows) {
    let page = rows.page
    let options = SGSimpleSettings.shared
    let strings = rows.presentationData.strings
    let hasTabs = !options.hideTabBar
    rows.group("lists.tabs")
    rows.toggle(id: "tabs.contacts", title: strings.Contacts_Title, state.calls.showContactsTab, enabled: hasTabs) { value in
        let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { $0.withUpdatedShowContactsTab(value) }).start()
    }
    rows.toggle(id: "tabs.calls", title: strings.Calls_TabTitle, state.calls.showTab, enabled: hasTabs) { value in
        let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { $0.withUpdatedShowTab(value) }).start()
    }
    if state.isNewsAvailable {
        rows.toggle("app.newsTab", !options.hideNewsTab, enabled: hasTabs) { options.hideNewsTab = !$0 }
    }
    rows.toggle("app.tabNames", options.showTabNames, enabled: hasTabs) { value in
        options.showTabNames = value
        page.askForRestart()
    }
    rows.toggle("app.tabSearch", options.tabBarSearchEnabled, enabled: hasTabs) { options.tabBarSearchEnabled = $0 }
    rows.toggle("app.hideTabs", options.hideTabBar) { value in
        options.hideTabBar = value
        page.askForRestart()
    }
    rows.group("lists.folders")
    rows.toggle("app.foldersBottom", state.experimental.foldersTabAtBottom) { value in
        yoruUpdateExperimental(context: context) { $0.foldersTabAtBottom = value }
    }
    rows.toggle("app.hideAllChats", options.allChatsHidden) { value in
        options.allChatsHidden = value
        page.askForRestart()
    }
    let lengths = SGSimpleSettings.AllChatsTitleLengthOverride.allCases
    let lengthTitles = lengths.map { length -> String in
        switch length {
        case .none:
            return rows.text("app.allChatsTitle.default")
        case .short:
            return strings.ChatList_Tabs_All
        case .long:
            return strings.ChatList_Tabs_AllChats
        }
    }
    rows.choice("app.allChatsTitle", titles: lengthTitles, selected: lengths.firstIndex(where: { $0.rawValue == options.allChatsTitleLengthOverride }) ?? 0) { options.allChatsTitleLengthOverride = lengths[$0].rawValue }
    rows.toggle("app.tightFolders", options.compactFolderNames) { value in
        options.compactFolderNames = value
        page.askForRestart()
    }
    rows.flag(.hideFolderCounters)
    rows.toggle("app.lastFolder", options.rememberLastFolder) { options.rememberLastFolder = $0 }
    rows.group("lists.chats")
    rows.toggle("app.compactList", options.compactChatList) { value in
        options.compactChatList = value
        page.askForRestart()
    }
    rows.toggle("app.shortPreview", options.chatListLines != SGSimpleSettings.ChatListLines.three.rawValue) { value in
        options.chatListLines = (value ? SGSimpleSettings.ChatListLines.one : SGSimpleSettings.ChatListLines.three).rawValue
        page.askForRestart()
    }
    rows.toggle("app.chatSwipes", !options.disableChatSwipeOptions) { value in
        options.disableChatSwipeOptions = !value
        page.askForRestart()
    }
    rows.toggle("app.deleteSwipe", !options.disableDeleteChatSwipeOption, enabled: !options.disableChatSwipeOptions) { value in
        options.disableDeleteChatSwipeOption = !value
        page.askForRestart()
    }
    rows.flag(.hideSimilarChannels)
    rows.group("lists.stories")
    rows.toggle("app.hideStories", options.hideStories) { options.hideStories = $0 }
    rows.toggle("app.repostToStory", options.showRepostToStoryV2) { options.showRepostToStoryV2 = $0 }
}

func yoruLookRows(context: AccountContext, rows: YoruRows) {
    let options = SGSimpleSettings.shared
    rows.group("look.profile")
    rows.toggle("app.profileId", options.showProfileId) { options.showProfileId = $0 }
    rows.flag(.hidePremiumStatuses)
    rows.flag(.hideWallet)
    rows.toggle("app.hidePhone", options.hidePhoneInSettings) { value in
        options.hidePhoneInSettings = value
        rows.page.askForRestart()
    }
    rows.notice("app.hidePhone.note")
    rows.group("look.colors")
    rows.slider("app.nameColors", options.accountColorsSaturation) { value in
        if options.accountColorsSaturation != value {
            options.accountColorsSaturation = value
        }
    }
    rows.notice("app.nameColors.note")
    if options.canUseNY {
        rows.group("look.newYear")
        let styles = SGSimpleSettings.NYStyle.allCases
        rows.choice("app.newYear", titles: styles.map { i18n("Settings.NY.Style.\($0.rawValue)", rows.lang) }, selected: styles.firstIndex(where: { $0.rawValue == options.nyStyle }) ?? 0) { options.nyStyle = styles[$0].rawValue }
    }
    rows.group()
    rows.flag(.localPremium)
    rows.notice("flag.localPremium.note")
}

func yoruBotRows(context: AccountContext, rows: YoruRows) {
    let general = YoruGeneralSettings.shared
    rows.group("bots.links")
    rows.toggle("general.ads", general.disableAds) { general.disableAds = $0 }
    rows.toggle("general.links", general.disableLinkWarning) { general.disableLinkWarning = $0 }
    rows.notice("general.links.note")
    rows.group("general.bots")
    rows.flag(.disableBotWidgets)
    rows.flag(.tapToRunWidgets, enabled: !YoruFlag.disableBotWidgets.isOn)
    rows.flag(.webAppsAsAndroid)
    rows.notice("flag.webAppsAsAndroid.note")
}

private func yoruOpenPinnedReactions(context: AccountContext, isChannel: Bool, page: YoruPage) {
    let lang = page.lang
    let settings = YoruPinnedReactions.shared
    let mode = YoruPinnedReactionsMode(
        title: yoruText(isChannel ? "pinned.channels" : "pinned.chats", lang),
        switchTitle: yoruText("pinned.enabled", lang),
        switchInfo: yoruText("pinned.note", lang),
        info: yoruText("pinned.edit.note", lang),
        save: { isOn, reactions in
            settings.setOn(isOn, isChannel: isChannel)
            settings.setReactions(reactions.compactMap { reaction -> YoruPinnedReaction? in
                switch reaction {
                case let .builtin(value):
                    return .emoji(value)
                case let .custom(fileId):
                    return .custom(fileId)
                case .stars:
                    return nil
                }
            }, isChannel: isChannel)
        }
    )
    let reactions = settings.reactions(isChannel: isChannel).map { reaction -> MessageReaction.Reaction in
        switch reaction {
        case let .emoji(value):
            return .builtin(value)
        case let .custom(fileId):
            return .custom(fileId)
        }
    }
    let _ = (yoruPinnedReactionsScreen(context: context, isOn: settings.isOn(isChannel: isChannel), reactions: reactions, mode: mode)
    |> take(1)
    |> deliverOnMainQueue).start(next: { [weak page] controller in
        page?.push(controller)
    })
}
