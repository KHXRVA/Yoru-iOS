import Foundation
import SwiftSignalKit
import TelegramCore
import LocalizedPeerData
import AccountContext
import UndoUI
import YoruSettings

private let yoruPeopleAddress = "https://raw.githubusercontent.com/KHXRVA/Yoru-iOS/yoru/Yoru/people.json"

public final class YoruPeopleLoader {
    public static let shared = YoruPeopleLoader()

    private var lastRequest: Date?

    private init() {
    }

    public func load() {
        if yoruDemoEnabled {
            return
        }
        if let lastRequest = self.lastRequest, Date().timeIntervalSince(lastRequest) < 60.0 * 60.0 {
            return
        }
        guard let url = URL(string: yoruPeopleAddress) else {
            return
        }
        self.lastRequest = Date()
        URLSession.shared.dataTask(with: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20.0)) { data, response, _ in
            guard let data, (response as? HTTPURLResponse)?.statusCode == 200, let text = String(data: data, encoding: .utf8) else {
                return
            }
            DispatchQueue.main.async {
                YoruPeople.shared.update(text)
            }
        }.resume()
    }
}

public func yoruHasBadge(_ peer: EnginePeer) -> Bool {
    return yoruPeerIdText(peer).flatMap { YoruPeople.shared.role(id: $0) } != nil
}

public func yoruShowBadge(context: AccountContext, peer: EnginePeer) {
    guard let role = yoruPeerIdText(peer).flatMap({ YoruPeople.shared.role(id: $0) }) else {
        return
    }
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let name = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
    let key = role == .developer ? "badge.developer" : "badge.supporter"
    let text = yoruText(key, presentationData.strings.baseLanguageCode).replacingOccurrences(of: "{name}", with: name)
    context.sharedContext.presentGlobalController(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: 3.0, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), nil)
}
