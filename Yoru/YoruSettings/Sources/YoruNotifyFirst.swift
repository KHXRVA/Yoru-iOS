import Foundation

public final class YoruNotifyFirst: @unchecked Sendable {
    public static let shared = YoruNotifyFirst()

    private static let key = "yoru.notifyFirst"

    private let store = YoruSettingsStore.shared

    private init() {
    }

    public func isOn(peerId: Int64) -> Bool {
        return self.store.intDictionary(YoruNotifyFirst.key)[String(peerId)] != nil
    }

    public func set(_ value: Bool, peerId: Int64) {
        var values = self.store.intDictionary(YoruNotifyFirst.key)
        if value {
            values[String(peerId)] = 1
        } else {
            values.removeValue(forKey: String(peerId))
        }
        self.store.setIntDictionary(values, YoruNotifyFirst.key)
    }
}
