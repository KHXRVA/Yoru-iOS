import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import ItemListUI
import PresentationDataUtils
import AccountContext
import SGItemListUI
import SGSettingsUI
import YoruSettings

public enum YoruSettingsPage: Hashable {
    case main
    case ghost
    case saving
    case media
    case general

    fileprivate var titleKey: String {
        switch self {
        case .main:
            return "Yoru"
        case .ghost:
            return "ghost"
        case .saving:
            return "saving"
        case .media:
            return "media"
        case .general:
            return "general"
        }
    }
}

private struct YoruSection: SGItemListSection {
    let rawValue: Int32
}

private struct YoruToggle: Hashable {
    let id: String
    let set: (Bool) -> Void

    static func ==(lhs: YoruToggle, rhs: YoruToggle) -> Bool {
        return lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(self.id)
    }
}

private struct YoruChoice: Hashable {
    let id: String
    let titles: [String]
    let selected: Int
    let select: (Int) -> Void

    static func ==(lhs: YoruChoice, rhs: YoruChoice) -> Bool {
        return lhs.id == rhs.id && lhs.titles == rhs.titles && lhs.selected == rhs.selected
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(self.id)
    }
}

private enum YoruLink: Hashable {
    case page(YoruSettingsPage)
    case more
    case channel
}

private enum YoruAction: Hashable {
    case clearMedia
}

private typealias YoruEntry = SGItemListUIEntry<YoruSection, YoruToggle, Int, YoruChoice, YoruLink, YoruAction>
private typealias YoruArguments = SGItemListArguments<YoruToggle, Int, YoruChoice, YoruLink, YoruAction>

private final class YoruEntriesBuilder {
    let lang: String
    private let counter = SGItemListCounter()
    private var section: Int32 = 0
    private(set) var entries: [YoruEntry] = []

    init(lang: String) {
        self.lang = lang
    }

    func nextSection(_ title: String? = nil) {
        self.section += 1
        if let title {
            self.entries.append(.header(id: self.counter.count, section: YoruSection(rawValue: self.section), text: yoruText(title, self.lang).uppercased(), badge: nil))
        }
    }

    func toggle(_ key: String, _ value: Bool, enabled: Bool = true, _ set: @escaping (Bool) -> Void) {
        self.entries.append(.toggle(id: self.counter.count, section: YoruSection(rawValue: self.section), settingName: YoruToggle(id: key, set: set), value: value, text: yoruText(key, self.lang), enabled: enabled))
    }

    func choice(_ key: String, titles: [String], selected: Int, enabled: Bool = true, _ select: @escaping (Int) -> Void) {
        let choice = YoruChoice(id: key, titles: titles, selected: selected, select: select)
        let value = selected >= 0 && selected < titles.count ? titles[selected] : ""
        self.entries.append(.oneFromManySelector(id: self.counter.count, section: YoruSection(rawValue: self.section), settingName: choice, text: yoruText(key, self.lang), value: value, enabled: enabled))
    }

    func link(_ key: String, _ link: YoruLink) {
        self.entries.append(.disclosure(id: self.counter.count, section: YoruSection(rawValue: self.section), link: link, text: yoruText(key, self.lang)))
    }

    func action(_ key: String, _ action: YoruAction, suffix: String) {
        self.entries.append(.action(id: self.counter.count, section: YoruSection(rawValue: self.section), actionType: action, text: yoruText(key, self.lang) + suffix, kind: .destructive))
    }

    func notice(_ key: String) {
        self.entries.append(.notice(id: self.counter.count, section: YoruSection(rawValue: self.section), text: yoruText(key, self.lang)))
    }
}

private func yoruEntries(page: YoruSettingsPage, presentationData: PresentationData, mediaBoxUsage: (count: Int, size: Int64), applyMediaLimits: @escaping () -> Void) -> [YoruEntry] {
    let builder = YoruEntriesBuilder(lang: presentationData.strings.baseLanguageCode)
    let lang = builder.lang
    let ghost = YoruGhostSettings.shared
    let save = YoruSaveSettings.shared
    let deleted = YoruDeletedSettings.shared

    switch page {
    case .main:
        builder.nextSection()
        builder.toggle("ghost.enable", ghost.isGhostModeActive) { ghost.setGhostModeActive($0) }
        builder.nextSection()
        builder.link("ghost", .page(.ghost))
        builder.link("saving", .page(.saving))
        builder.link("media", .page(.media))
        builder.link("general", .page(.general))
        builder.nextSection()
        builder.link("more", .more)
        builder.link("channel", .channel)
    case .ghost:
        builder.nextSection()
        builder.toggle("ghost.enable", ghost.isGhostModeActive) { ghost.setGhostModeActive($0) }
        builder.nextSection()
        builder.toggle("ghost.read", ghost.value(.hideReadMessages)) { ghost.set(.hideReadMessages, $0) }
        builder.toggle("ghost.stories", ghost.value(.hideReadStories)) { ghost.set(.hideReadStories, $0) }
        builder.toggle("ghost.online", ghost.value(.hideOnline)) { ghost.set(.hideOnline, $0) }
        builder.toggle("ghost.typing", ghost.value(.hideTyping)) { ghost.set(.hideTyping, $0) }
        builder.toggle("ghost.offline", ghost.value(.automaticOffline)) { ghost.set(.automaticOffline, $0) }
        builder.notice("ghost.note")
        builder.nextSection()
        builder.toggle("ghost.markRead", ghost.markReadAfterAction) { ghost.markReadAfterAction = $0 }
        builder.notice("ghost.markRead.note")
        builder.nextSection()
        builder.toggle("ghost.schedule", ghost.value(.useScheduledMessages)) { ghost.useScheduledMessages = $0 }
        builder.notice("ghost.schedule.note")
        builder.nextSection()
        builder.choice("ghost.silent", titles: ["ghost.silent.never", "ghost.silent.ghost", "ghost.silent.always"].map { yoruText($0, lang) }, selected: ghost.sendWithoutSound.rawValue) { index in
            ghost.sendWithoutSound = YoruGhostSettings.SendWithoutSound(rawValue: index) ?? .never
        }
    case .saving:
        builder.nextSection()
        builder.toggle("saving.deleted", save.saveDeletedMessages) { save.saveDeletedMessages = $0 }
        builder.toggle("saving.channels", save.saveInChannels, enabled: save.saveDeletedMessages) { save.saveInChannels = $0 }
        builder.toggle("saving.comments", save.saveInComments, enabled: save.saveDeletedMessages) { save.saveInComments = $0 }
        builder.nextSection()
        builder.toggle("saving.edits", save.saveMessagesHistory) { save.saveMessagesHistory = $0 }
        builder.toggle("saving.bots", save.saveForBots, enabled: save.saveDeletedMessages || save.saveMessagesHistory) { save.saveForBots = $0 }
        builder.toggle("saving.readDate", save.saveReadDate) { save.saveReadDate = $0 }
        builder.toggle("saving.lastSeen", save.saveLocalOnline) { save.saveLocalOnline = $0 }
        builder.nextSection()
        builder.choice("saving.mark", titles: YoruDeletedSettings.marks.map { $0.isEmpty ? yoruText("saving.mark.none", lang) : $0 }, selected: deleted.markIndex) { deleted.markIndex = $0 }
        builder.toggle("saving.transparent", deleted.isTransparent) { deleted.isTransparent = $0 }
    case .media:
        builder.nextSection("media.kinds")
        for kind in YoruMediaKind.allCases {
            builder.toggle("media.\(kind.rawValue)", deleted.saves(kind), enabled: save.saveDeletedMessages) { deleted.setSaves($0, kind) }
        }
        builder.notice("media.note")
        builder.nextSection("media.storage")
        let limits = YoruDeletedSettings.limits
        let formatting = DataSizeStringFormatting(presentationData: presentationData)
        builder.choice("media.limit", titles: limits.map { $0 == 0 ? yoruText("media.limit.none", lang) : dataSizeString(Int64($0) * 1024 * 1024, formatting: formatting) }, selected: limits.firstIndex(of: deleted.limitMegabytes) ?? 0) { index in
            deleted.limitMegabytes = limits[index]
            applyMediaLimits()
        }
        let days = YoruDeletedSettings.days
        builder.choice("media.days", titles: days.map { yoruText("media.days.\($0)", lang) }, selected: days.firstIndex(of: deleted.keepDays) ?? 0) { index in
            deleted.keepDays = days[index]
            applyMediaLimits()
        }
        if mediaBoxUsage.count > 0 {
            builder.nextSection()
            builder.action("media.clear", .clearMedia, suffix: " (\(dataSizeString(mediaBoxUsage.size, formatting: formatting)))")
        }
    case .general:
        builder.nextSection()
        let general = YoruGeneralSettings.shared
        builder.toggle("general.ads", general.disableAds) { general.disableAds = $0 }
        builder.toggle("general.links", general.disableLinkWarning) { general.disableLinkWarning = $0 }
        builder.notice("general.links.note")
        builder.nextSection("general.quality")
        let bitrates = YoruGeneralSettings.voiceBitrates
        builder.choice("voice.quality", titles: bitrates.map { yoruText("voice.quality.\($0)", lang) }, selected: bitrates.firstIndex(of: general.voiceBitrate) ?? bitrates.count - 1) { general.voiceBitrate = bitrates[$0] }
        let sizes = YoruGeneralSettings.roundVideoSizes
        builder.choice("round.size", titles: sizes.map { "\($0)%" }, selected: sizes.firstIndex(of: general.roundVideoSize) ?? 2) { general.roundVideoSize = sizes[$0] }
        builder.nextSection("general.confirm")
        for kind in YoruSendKind.allCases {
            builder.toggle("confirm.\(kind.rawValue)", general.confirms(kind)) { general.setConfirms($0, kind) }
        }
        builder.notice("confirm.note")
    }
    return builder.entries
}

public func yoruSettingsController(context: AccountContext, page: YoruSettingsPage = .main) -> ViewController {
    let updatePromise = ValuePromise(true, ignoreRepeated: false)
    let deletedMedia = context.engine.resources.yoruDeletedMedia()
    var pushImpl: ((ViewController) -> Void)?
    var presentChoiceImpl: ((YoruChoice) -> Void)?
    var openChannelImpl: (() -> Void)?

    let arguments = YoruArguments(
        context: context,
        setBoolValue: { toggle, value in
            let wasHidden = YoruGhostSettings.shared.suppressOnlineStatus
            toggle.set(value)
            if !wasHidden && YoruGhostSettings.shared.suppressOnlineStatus {
                YoruGhostLastSeen.shared.recordNow()
            }
            updatePromise.set(true)
        },
        setOneFromManyValue: { choice in
            presentChoiceImpl?(choice)
        },
        openDisclosureLink: { link in
            switch link {
            case let .page(page):
                pushImpl?(yoruSettingsController(context: context, page: page))
            case .more:
                pushImpl?(sgSettingsController(context: context))
            case .channel:
                openChannelImpl?()
            }
        },
        action: { action in
            switch action {
            case .clearMedia:
                deletedMedia.removeAll()
                updatePromise.set(true)
            }
        }
    )

    let usage = updatePromise.get()
    |> mapToSignal { _ -> Signal<(count: Int, size: Int64), NoError> in
        return deletedMedia.usage()
    }
    let signal = combineLatest(queue: .mainQueue(), usage, context.sharedContext.presentationData)
    |> map { usage, presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let title = yoruText(page.titleKey, presentationData.strings.baseLanguageCode)
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let entries = yoruEntries(page: page, presentationData: presentationData, mediaBoxUsage: usage, applyMediaLimits: {
            deletedMedia.applySettings()
        })
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, ensureVisibleItemTag: nil, initialScrollToItem: nil)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    pushImpl = { [weak controller] target in
        (controller?.navigationController as? NavigationController)?.pushViewController(target)
    }
    presentChoiceImpl = { [weak controller] choice in
        guard let controller else {
            return
        }
        let options = choice.titles.enumerated().map { index, title in
            return SGOneFromManyOption(title: title, isSelected: index == choice.selected, action: {
                choice.select(index)
                updatePromise.set(true)
            })
        }
        sgPresentOneFromManySelector(controller: controller, setting: choice, presentationData: context.sharedContext.currentPresentationData.with { $0 }, options: options)
    }
    openChannelImpl = { [weak controller] in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: "https://t.me/YoruGram", forceExternal: false, presentationData: presentationData, navigationController: controller?.navigationController as? NavigationController, dismissInput: {})
    }
    return controller
}
