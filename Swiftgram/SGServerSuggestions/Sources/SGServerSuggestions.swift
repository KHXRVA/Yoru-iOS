import SGSimpleSettings

import Foundation
import Postbox
import SwiftSignalKit
import YoruSettings

private var sgDismissedSuggestionsPromise = ValuePromise<Set<String>>(Set())
private var sgDismissedSuggestions: Set<String> = Set() {
    didSet {
        sgDismissedSuggestionsPromise.set(sgDismissedSuggestions)
    }
}

public func dismissSGProvidedSuggestion(suggestionId: String) {
    sgDismissedSuggestions.insert(suggestionId)
    SGSimpleSettings.shared.dismissedSGSuggestions.append(suggestionId)
}

private func yoruRemoteChanges() -> Signal<Void, NoError> {
    return Signal { subscriber in
        subscriber.putNext(Void())
        let observer = NotificationCenter.default.addObserver(forName: YoruRemote.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

public func getSGProvidedSuggestions(lang: String) -> Signal<Data?, NoError> {
    return combineLatest(yoruRemoteChanges(), sgDismissedSuggestionsPromise.get())
    |> map { _, dismissed -> Data? in
        let items = YoruRemote.shared.news(lang: lang).filter { item in
            return !dismissed.contains(item.id) && !SGSimpleSettings.shared.dismissedSGSuggestions.contains(item.id)
        }.map { item -> [String: Any] in
            return ["id": item.id, "type": "SG_URL", "title": item.title, "text": item.text, "url": item.url]
        }
        return try? JSONSerialization.data(withJSONObject: items, options: [.sortedKeys])
    }
    |> distinctUntilChanged
}
