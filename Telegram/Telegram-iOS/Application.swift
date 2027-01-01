import UIKit
import YoruFocus

let yoruFocusTypes: [Any.Type] = {
    if #available(iOS 17.0, *) {
        return [YoruFocusFilter.self, YoruToggleGhostIntent.self, YoruConnectIntent.self]
    }
    if #available(iOS 16.0, *) {
        return [YoruFocusFilter.self, YoruToggleGhostIntent.self]
    }
    return []
}()

@objc(Application) class Application: UIApplication {
    override func sendEvent(_ event: UIEvent) {
        super.sendEvent(event)
    }
}
