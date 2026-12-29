import Foundation

public final class YoruHiddenUnread: @unchecked Sendable {
    public static let shared = YoruHiddenUnread()

    private static let storageKey = "yoru.hiddenUnread"
    private static let limit = 200

    private let store = YoruSettingsStore.shared
    private let lock = NSLock()
    private var ids: [String: [Int32]] = [:]

    private init() {
        if let data = self.store.string(YoruHiddenUnread.storageKey).data(using: .utf8), let value = try? JSONDecoder().decode([String: [Int32]].self, from: data) {
            self.ids = value
        }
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

    public func reset() {
        self.update { $0.removeAll() }
    }

    private func update(_ f: (inout [String: [Int32]]) -> Void) {
        self.lock.lock()
        var updated = self.ids
        f(&updated)
        guard updated != self.ids else {
            self.lock.unlock()
            return
        }
        self.ids = updated
        self.lock.unlock()
        if let data = try? JSONEncoder().encode(updated), let text = String(data: data, encoding: .utf8) {
            self.store.setSilently(text, YoruHiddenUnread.storageKey)
        }
    }
}
