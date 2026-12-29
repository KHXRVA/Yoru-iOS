import Foundation

public let yoruFiltersDidChangeNotification = Notification.Name("YoruFiltersDidChange")

public struct YoruFilter: Codable, Equatable {
    public var id: String
    public var text: String
    public var enabled: Bool
    public var reversed: Bool
    public var caseInsensitive: Bool
    public var dialogId: Int64?

    public init(id: String = UUID().uuidString.lowercased(), text: String = "", enabled: Bool = true, reversed: Bool = false, caseInsensitive: Bool = true, dialogId: Int64? = nil) {
        self.id = id
        self.text = text
        self.enabled = enabled
        self.reversed = reversed
        self.caseInsensitive = caseInsensitive
        self.dialogId = dialogId
    }

    public var isValid: Bool {
        return !self.text.isEmpty && self.expression != nil
    }

    fileprivate var expression: NSRegularExpression? {
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if self.caseInsensitive {
            options.insert(.caseInsensitive)
        }
        return try? NSRegularExpression(pattern: self.text, options: options)
    }
}

public struct YoruFilterExclusion: Codable, Hashable {
    public var dialogId: Int64
    public var filterId: String

    public init(dialogId: Int64, filterId: String) {
        self.dialogId = dialogId
        self.filterId = filterId
    }
}

private struct YoruFiltersBackup: Codable {
    var version: Int
    var filters: [YoruFilter]?
    var exclusions: [YoruFilterExclusion]?
    var removeFiltersById: [String]?
    var removeExclusions: [YoruFilterExclusion]?
}

public final class YoruFilters: @unchecked Sendable {
    public static let shared = YoruFilters()

    private struct Compiled {
        let filter: YoruFilter
        let expression: NSRegularExpression
    }

    private static let storageKey = "yoru.filters"
    private static let shadowBanKey = "yoru.shadowBan"
    private static let backupVersion = 2

    private let store = YoruSettingsStore.shared
    private let lock = NSRecursiveLock()
    private var filters: [YoruFilter] = []
    private var exclusions: Set<YoruFilterExclusion> = []
    private var compiled: [Compiled] = []
    private var shadowBanned: Set<Int64> = []
    private var revealed: Set<Int64> = []
    private var hidden: Set<String> = []
    private var results: [String: Bool] = [:]

    private init() {
        if let data = self.store.string(YoruFilters.storageKey).data(using: .utf8), let backup = try? JSONDecoder().decode(YoruFiltersBackup.self, from: data) {
            self.filters = backup.filters ?? []
            self.exclusions = Set(backup.exclusions ?? [])
        }
        self.shadowBanned = Set(self.store.intDictionary(YoruFilters.shadowBanKey).keys.compactMap(Int64.init))
        self.compile()
    }

    private func compile() {
        self.compiled = self.filters.compactMap { filter in
            guard filter.enabled, !filter.text.isEmpty, let expression = filter.expression else {
                return nil
            }
            return Compiled(filter: filter, expression: expression)
        }
        self.results.removeAll()
    }

    private func locked<T>(_ f: () -> T) -> T {
        self.lock.lock()
        defer { self.lock.unlock() }
        return f()
    }

    private func changed() {
        self.locked {
            self.compile()
            let backup = YoruFiltersBackup(version: YoruFilters.backupVersion, filters: self.filters, exclusions: Array(self.exclusions))
            if let data = try? JSONEncoder().encode(backup), let text = String(data: data, encoding: .utf8) {
                self.store.setString(text, YoruFilters.storageKey)
            }
        }
        YoruHiddenUnread.shared.reset()
        self.notify()
    }

    public func notify() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: yoruFiltersDidChangeNotification, object: nil)
        }
    }

    public func list(dialogId: Int64?) -> [YoruFilter] {
        return self.locked { self.filters.filter { $0.dialogId == dialogId } }
    }

    public func save(_ filter: YoruFilter) {
        self.locked {
            if let index = self.filters.firstIndex(where: { $0.id == filter.id }) {
                self.filters[index] = filter
            } else {
                self.filters.append(filter)
            }
        }
        self.changed()
    }

    public func remove(id: String) {
        self.locked {
            self.filters.removeAll(where: { $0.id == id })
            self.exclusions = self.exclusions.filter { $0.filterId != id }
        }
        self.changed()
    }

    public func isExcluded(filterId: String, dialogId: Int64) -> Bool {
        return self.locked { self.exclusions.contains(YoruFilterExclusion(dialogId: dialogId, filterId: filterId)) }
    }

    public func setExcluded(_ value: Bool, filterId: String, dialogId: Int64) {
        self.locked {
            let exclusion = YoruFilterExclusion(dialogId: dialogId, filterId: filterId)
            if value {
                self.exclusions.insert(exclusion)
            } else {
                self.exclusions.remove(exclusion)
            }
        }
        self.changed()
    }

    public func matches(_ text: @autoclosure () -> String, dialogId: Int64, cacheKey: String) -> Bool {
        self.lock.lock()
        if let result = self.results[cacheKey] {
            self.lock.unlock()
            return result
        }
        let compiled = self.compiled
        let exclusions = self.exclusions
        self.lock.unlock()
        if compiled.isEmpty {
            return false
        }
        let value = text()
        let range = NSRange(location: 0, length: (value as NSString).length)
        var result = false
        for item in compiled {
            if let filterDialogId = item.filter.dialogId {
                if filterDialogId != dialogId {
                    continue
                }
            } else if exclusions.contains(YoruFilterExclusion(dialogId: dialogId, filterId: item.filter.id)) {
                continue
            }
            let found = item.expression.firstMatch(in: value, options: [], range: range) != nil
            if found != item.filter.reversed {
                result = true
                break
            }
        }
        self.locked {
            if self.results.count > 20000 {
                self.results.removeAll()
            }
            self.results[cacheKey] = result
        }
        return result
    }

    public func isShadowBanned(_ dialogId: Int64) -> Bool {
        return self.locked { self.shadowBanned.contains(dialogId) }
    }

    public var shadowBannedIds: [Int64] {
        return self.locked { self.shadowBanned.sorted() }
    }

    public func setShadowBanned(_ value: Bool, _ dialogId: Int64) {
        self.locked {
            if value {
                self.shadowBanned.insert(dialogId)
            } else {
                self.shadowBanned.remove(dialogId)
            }
            var values: [String: Int] = [:]
            for id in self.shadowBanned {
                values[String(id)] = 1
            }
            self.store.setIntDictionary(values, YoruFilters.shadowBanKey)
        }
        self.notify()
    }

    public func isRevealed(_ dialogId: Int64) -> Bool {
        return self.locked { self.revealed.contains(dialogId) }
    }

    public func setRevealed(_ value: Bool, _ dialogId: Int64) {
        self.locked {
            if value {
                self.revealed.insert(dialogId)
            } else {
                self.revealed.remove(dialogId)
            }
        }
        self.notify()
    }

    public func hide(messageKey: String) {
        self.locked { let _ = self.hidden.insert(messageKey) }
        self.notify()
    }

    public func isHidden(messageKey: String) -> Bool {
        return self.locked { !self.hidden.isEmpty && self.hidden.contains(messageKey) }
    }

    public func exportText() -> String? {
        let object: [String: Any] = self.locked {
            return [
                "version": YoruFilters.backupVersion,
                "filters": self.filters.map { filter -> [String: Any] in
                    return [
                        "id": filter.id,
                        "text": filter.text,
                        "enabled": filter.enabled,
                        "reversed": filter.reversed,
                        "caseInsensitive": filter.caseInsensitive,
                        "dialogId": filter.dialogId.flatMap { NSNumber(value: $0) } ?? NSNull(),
                    ]
                },
                "exclusions": self.exclusions.map { ["dialogId": NSNumber(value: $0.dialogId), "filterId": $0.filterId] as [String: Any] },
                "removeFiltersById": NSNull(),
                "removeExclusions": NSNull(),
                "peers": [String: String](),
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public func importText(_ text: String) -> Int? {
        guard let data = text.data(using: .utf8), let backup = try? JSONDecoder().decode(YoruFiltersBackup.self, from: data), backup.version <= YoruFilters.backupVersion else {
            return nil
        }
        var changes = 0
        self.locked {
            for filter in backup.filters ?? [] where !filter.id.isEmpty {
                if let index = self.filters.firstIndex(where: { $0.id.lowercased() == filter.id.lowercased() }) {
                    if self.filters[index] != filter {
                        self.filters[index] = filter
                        changes += 1
                    }
                } else {
                    self.filters.append(filter)
                    changes += 1
                }
            }
            for exclusion in backup.exclusions ?? [] where !self.exclusions.contains(exclusion) {
                self.exclusions.insert(exclusion)
                changes += 1
            }
            for id in backup.removeFiltersById ?? [] {
                if self.filters.contains(where: { $0.id == id }) {
                    self.filters.removeAll(where: { $0.id == id })
                    self.exclusions = self.exclusions.filter { $0.filterId != id }
                    changes += 1
                }
            }
            for exclusion in backup.removeExclusions ?? [] {
                if self.exclusions.remove(exclusion) != nil {
                    changes += 1
                }
            }
        }
        if changes > 0 {
            self.changed()
        }
        return changes
    }
}
