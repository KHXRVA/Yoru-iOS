import Foundation

public final class YoruShotSettings: @unchecked Sendable {
    public static let shared = YoruShotSettings()

    public enum Key: String, CaseIterable {
        case style
        case background
        case avatars
        case names
        case hideDate
    }

    private let store = YoruSettingsStore.shared

    private init() {
        self.store.register(defaults: Dictionary(uniqueKeysWithValues: Key.allCases.map { ("yoru.shot.\($0.rawValue)", 0) }))
    }

    public func value(_ key: Key) -> Int {
        return self.store.int("yoru.shot.\(key.rawValue)")
    }

    public func set(_ value: Int, _ key: Key) {
        self.store.setInt(value, "yoru.shot.\(key.rawValue)")
    }
}
