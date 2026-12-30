import Foundation

public let yoruHiddenUnreadDidChangeNotification = Notification.Name("YoruHiddenUnreadDidChange")

public final class YoruHiddenUnread: @unchecked Sendable {
    public static let shared = YoruHiddenUnread()

    private static let storageKey = "yoru.hiddenUnread"
    private static let limit = 200

    private let store = YoruSettingsStore.shared
    private let lock = NSLock()
    private var ids: [String: [Int32]] = [:]

    private init() {
        self.ids = self.load()
    }

    private func load() -> [String: [Int32]] {
        guard let data = self.store.userDefaults.string(forKey: YoruHiddenUnread.storageKey)?.data(using: .utf8) else {
            return [:]
        }
        return (try? JSONDecoder().decode([String: [Int32]].self, from: data)) ?? [:]
    }

    private static func key(accountId: Int64, peerId: Int64) -> String {
        return "\(accountId)_\(peerId)"
    }

    public func add(_ messageIds: [Int32], accountId: Int64, peerId: Int64, readId: Int32) {
        let key = YoruHiddenUnread.key(accountId: accountId, peerId: peerId)
        self.update { ids in
            let merged = Set(ids[key] ?? []).union(messageIds).filter { $0 > readId }.sorted()
            ids[key] = merged.isEmpty ? nil : Array(merged.suffix(YoruHiddenUnread.limit))
        }
    }

    public func remove(_ messageId: Int32, peerId: Int64) {
        let suffix = "_\(peerId)"
        self.lock.lock()
        let isKnown = self.ids.contains(where: { $0.key.hasSuffix(suffix) && $0.value.contains(messageId) })
        self.lock.unlock()
        guard isKnown else {
            return
        }
        self.update { ids in
            for (key, value) in ids where key.hasSuffix(suffix) {
                let remaining = value.filter { $0 != messageId }
                ids[key] = remaining.isEmpty ? nil : remaining
            }
        }
    }

    public func count(accountId: Int64, peerId: Int64, readId: Int32) -> Int32 {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let value = self.ids[YoruHiddenUnread.key(accountId: accountId, peerId: peerId)] else {
            return 0
        }
        return Int32(value.filter { $0 > readId }.count)
    }

    public func peerIds(accountId: Int64) -> Set<Int64> {
        let prefix = "\(accountId)_"
        self.lock.lock()
        defer { self.lock.unlock() }
        return Set(self.ids.keys.compactMap { $0.hasPrefix(prefix) ? Int64($0.dropFirst(prefix.count)) : nil })
    }

    public func reload() {
        self.update { _ in }
    }

    public func reset() {
        self.update { $0.removeAll() }
    }

    private func update(_ f: (inout [String: [Int32]]) -> Void) {
        self.lock.lock()
        let previousKeys = Set(self.ids.keys)
        let stored = self.load()
        var updated = stored
        f(&updated)
        self.ids = updated
        if updated != stored, let data = try? JSONEncoder().encode(updated), let text = String(data: data, encoding: .utf8) {
            self.store.setSilently(text, YoruHiddenUnread.storageKey)
        }
        let notify = previousKeys != Set(updated.keys)
        self.lock.unlock()
        if notify {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: yoruHiddenUnreadDidChangeNotification, object: nil)
            }
        }
    }
}
