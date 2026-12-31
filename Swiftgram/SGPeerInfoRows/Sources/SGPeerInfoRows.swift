import SGSimpleSettings
import SGStrings
import Foundation
import UIKit
import AccountContext
import TelegramPresentationData
import TelegramCore
import PeerInfoData
import YoruPeerMenu

func yoruPeerIdItems(data: PeerInfoScreenData, context: AccountContext, presentationData: PresentationData, interaction: PeerInfoInteraction) -> [PeerInfoScreenItem] {
    guard SGSimpleSettings.shared.showProfileId, let peer = data.peer, let idText = yoruPeerIdText(peer) else {
        return []
    }
    let lang = presentationData.strings.baseLanguageCode
    let hasDate = yoruPeerHasDate(peer)
    let estimate = data.regDate.flatMap { ($0.from + $0.to) / 2 }
    return [PeerInfoScreenLabeledValueItem(id: "yoruPeerId", context: context, label: yoruDatacenterText(peer) ?? "ID", text: idText, textColor: .accent, icon: hasDate ? .yoruDate : nil, action: { _, _ in
        UIPasteboard.general.string = idText
        interaction.notifyTextCopied()
    }, longTapAction: nil, iconAction: hasDate ? {
        yoruShowPeerDate(context: context, peer: peer, estimate: estimate)
    } : nil, contextAction: { node, gesture, _ in
        interaction.openSgContextMenu(node, gesture, .copy(text: idText, copyTitle: i18n("Chat.ID.Copy", lang), copiedTitle: i18n("Chat.ID.Copied", lang)))
    }, requestLayout: { _ in
        interaction.requestLayout(false)
    })]
}

func sgPeerInfoSettingsItems(context: AccountContext, paymentsEnabled: Bool, presentationData: PresentationData, interaction: PeerInfoInteraction) -> [PeerInfoScreenItem] {
    let hasNewFeatures = {
        return false
    }
    let swiftgramLabel: PeerInfoScreenDisclosureItem.Label
    if hasNewFeatures() {
        swiftgramLabel = .titleBadge(presentationData.strings.Settings_New, presentationData.theme.list.itemAccentColor)
    } else {
        swiftgramLabel = .none
    }

    var items: [PeerInfoScreenItem] = []
    items.append(PeerInfoScreenDisclosureItem(id: 1, label: swiftgramLabel, text: "Yoru", icon: PresentationResourcesSettings.yoru, action: {
        interaction.openSettings(.swiftgram)
    }))
    return items
}
