import Foundation
import Display
import AccountContext
import PresentationDataUtils
import YoruSettings

extension ChatControllerImpl {
    func yoruConfirmSending(_ kind: YoruSendKind, send: @escaping () -> Void) -> Bool {
        if self.yoruSendIsConfirmed || !YoruGeneralSettings.shared.confirms(kind) {
            return false
        }
        let strings = self.presentationData.strings
        self.present(textAlertController(context: self.context, title: nil, text: yoruText("confirm.\(kind.rawValue).text", strings.baseLanguageCode), actions: [
            TextAlertAction(type: .genericAction, title: strings.Common_No, action: {}),
            TextAlertAction(type: .defaultAction, title: strings.Common_Yes, action: { [weak self] in
                guard let self else {
                    return
                }
                self.yoruSendIsConfirmed = true
                send()
                self.yoruSendIsConfirmed = false
            })
        ]), in: .window(.root))
        return true
    }
}
