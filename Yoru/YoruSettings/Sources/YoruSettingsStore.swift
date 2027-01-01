import Foundation
import SGAppGroupIdentifier

public let yoruSettingsDidChangeNotification = YoruSettingsStore.didChangeNotification

public func yoruResetSettings() {
    YoruSettingsStore.shared.reset()
}

final class YoruSettingsStore: @unchecked Sendable {
    static let shared = YoruSettingsStore()

    static let didChangeNotification = Notification.Name("YoruSettingsDidChange")

    private static let keptPrefixes = ["yoru.filters", "yoru.shadowBan", "yoru.exclusions", "yoru.notifyFirst", "yoru.notifyWeb", "yoru.hiddenUnread", "yoru.plugin", "yoru.remote", "yoru.ghost.lastSeen", "yoru.ghost.accounts"]

    let userDefaults: UserDefaults
    private let lock = NSRecursiveLock()
    private var values: [String: Any] = [:]
    private var explicitlyWrittenKeys: Set<String> = []
    private var batchDepth = 0

    private init() {
        self.userDefaults = yoruSharedDefaults()
        self.userDefaults.register(defaults: [
            "yoru.flag.suggestGhostForStories": true,
            "yoru.flag.keepOneTimeMedia": true,
        ])
    }

    func register(defaults: [String: Any]) {
        self.userDefaults.register(defaults: defaults)
    }

    func bool(_ key: String) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let value = self.values[key] as? Bool {
            return value
        }
        let value = self.userDefaults.bool(forKey: key)
        self.values[key] = value
        return value
    }

    func setBool(_ value: Bool, _ key: String) {
        self.setValue(value, key)
    }

    func int(_ key: String) -> Int {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let value = self.values[key] as? Int {
            return value
        }
        let value = self.userDefaults.integer(forKey: key)
        self.values[key] = value
        return value
    }

    func setInt(_ value: Int, _ key: String) {
        self.setValue(value, key)
    }

    func string(_ key: String) -> String {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let value = self.values[key] as? String {
            return value
        }
        let value = self.userDefaults.string(forKey: key) ?? ""
        self.values[key] = value
        return value
    }

    func setString(_ value: String, _ key: String) {
        self.setValue(value, key)
    }

    func setSilently(_ value: String, _ key: String) {
        self.lock.lock()
        self.values[key] = value
        self.lock.unlock()
        self.userDefaults.set(value, forKey: key)
    }

    func intDictionary(_ key: String) -> [String: Int] {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let value = self.values[key] as? [String: Int] {
            return value
        }
        let value = self.userDefaults.dictionary(forKey: key) as? [String: Int] ?? [:]
        self.values[key] = value
        return value
    }

    func setIntDictionary(_ value: [String: Int], _ key: String) {
        self.setValue(value, key)
    }

    func performBatchUpdates(_ updates: () -> Void) {
        self.lock.lock()
        self.batchDepth += 1
        self.lock.unlock()
        updates()
        self.lock.lock()
        self.batchDepth -= 1
        let notify = self.batchDepth == 0
        self.lock.unlock()
        if notify {
            NotificationCenter.default.post(name: YoruSettingsStore.didChangeNotification, object: nil)
        }
    }

    func reset() {
        self.lock.lock()
        for key in self.userDefaults.dictionaryRepresentation().keys where key.hasPrefix("yoru.") && !YoruSettingsStore.keptPrefixes.contains(where: { key.hasPrefix($0) }) {
            self.userDefaults.removeObject(forKey: key)
        }
        self.values.removeAll()
        self.explicitlyWrittenKeys.removeAll()
        self.lock.unlock()
        NotificationCenter.default.post(name: YoruSettingsStore.didChangeNotification, object: nil)
    }

    private func setValue<Value: Equatable>(_ value: Value, _ key: String) {
        self.lock.lock()
        if let current = self.values[key] as? Value, current == value, self.explicitlyWrittenKeys.contains(key) {
            self.lock.unlock()
            return
        }
        self.values[key] = value
        self.explicitlyWrittenKeys.insert(key)
        self.userDefaults.set(value, forKey: key)
        let notify = self.batchDepth == 0
        self.lock.unlock()
        if notify {
            NotificationCenter.default.post(name: YoruSettingsStore.didChangeNotification, object: nil)
        }
    }
}
