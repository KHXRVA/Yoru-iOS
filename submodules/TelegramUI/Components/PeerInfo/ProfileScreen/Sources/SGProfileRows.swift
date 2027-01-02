import SGSimpleSettings
import SGStrings
import Foundation
import TelegramPresentationData
import PeerInfoData
import ProfileModel
import YoruPeerMenu
import YoruSettings

extension ProfileScreenComponent {
    static func yoruPeerIdRows(data: PeerInfoScreenData, strings: PresentationStrings) -> [(row: ProfileInfoCardView.Row, interaction: ProfileRowInteraction)] {
        guard SGSimpleSettings.shared.showProfileId, let peer = data.peer, let idText = yoruPeerIdText(peer) else {
            return []
        }
        let lang = strings.baseLanguageCode
        let label = yoruDatacenterText(peer) ?? "ID"
        let hasDate = yoruPeerHasDate(peer)
        let copyAction = ProfileAction.sgCopyProfileValue(text: idText, copiedTitle: i18n("Chat.ID.Copied", lang))
        let row = ProfileInfoCardView.Row(
            id: "yoruPeerId",
            label: label,
            value: NSAttributedString(string: idText, attributes: ProfileInfoCardView.valueAttributes(color: ProfileInfoCardView.textSentinels.value)),
            icon: hasDate ? .calendar : nil,
            hasTap: true,
            hasMenu: true,
            accessibilityLabel: "\(label), \(idText)",
            accessibilityMoreLabel: strings.Common_More,
            iconAccessibilityLabel: hasDate ? yoruText("date", lang) : nil
        )
        let menu = ProfileMenuItem(kind: .sgCopyProfileValue(title: i18n("Chat.ID.Copy", lang)), action: copyAction)
        return [(row, ProfileRowInteraction(tap: .perform(copyAction), menu: [.item(menu)], iconAction: hasDate ? .yoruShowPeerDate : nil))]
    }
}
