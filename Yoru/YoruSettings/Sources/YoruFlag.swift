import Foundation

public enum YoruFlag: String, CaseIterable {
    case hideChannelReactions
    case hideGroupReactions
    case hidePrivateReactions
    case hidePremiumStatuses
    case hideSimilarChannels
    case disableCustomBackgrounds
    case hideShareButton
    case simpleReplies
    case hideBadge
    case hideFolderCounters
    case hideJoinMessages
    case filterZalgo
    case streamerMode
    case filtersEnabled
    case filtersInChats
    case hideFromBlocked
    case pinnedReactionsInChats
    case pinnedReactionsInChannels
    case hideReplyOnForward
    case ghostByFocus
    case disableGreeting
    case hideDictation
    case disableBotWidgets
    case keepRestrictions
    case keepOneTimeMedia
    case suggestGhostForStories
    case localPremium
    case improveLinks
    case hideGiftButton
    case hideCommandsButton
    case hideAutoDeleteButton
    case hideAIButton
    case onlyOwnStickers
    case unlimitedRecentStickers
    case webAppsAsAndroid
    case hideFilteredFromCounter
    case ghostPerAccount
    case backgroundNotifications

    public var isOn: Bool {
        return YoruSettingsStore.shared.bool("yoru.flag.\(self.rawValue)")
    }

    public func set(_ value: Bool) {
        YoruSettingsStore.shared.setBool(value, "yoru.flag.\(self.rawValue)")
    }
}

public var yoruRecentStickersLimit: Int {
    return YoruFlag.unlimitedRecentStickers.isOn ? 200 : 20
}
