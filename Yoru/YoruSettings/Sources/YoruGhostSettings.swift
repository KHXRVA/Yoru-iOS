import Foundation

public final class YoruGhostSettings: @unchecked Sendable {
    public static let shared = YoruGhostSettings()

    public enum Keys: String, CaseIterable {
        case ghostMode
        case hideReadMessages
        case hideReadStories
        case hideOnline
        case hideTyping
        case automaticOffline
        case markReadAfterAction
        case useScheduledMessages
        case sendWithoutSound
        case suggestGhostModeBeforeViewingStory
        case displayGhostStatus
    }

    public enum SendWithoutSound: Int, CaseIterable {
        case never = 0
        case inGhostMode = 1
        case always = 2
    }

    private static let accountsKey = "yoru.ghost.accounts"
    private static let accountsLock = NSLock()
    nonisolated(unsafe) private static var accounts: [Int64: YoruGhostSettings] = [:]

    public static func current(accountId: Int64?) -> YoruGhostSettings {
        guard let accountId, YoruFlag.ghostPerAccount.isOn else {
            return shared
        }
        accountsLock.lock()
        if let settings = accounts[accountId] {
            accountsLock.unlock()
            return settings
        }
        let settings = YoruGhostSettings(prefix: "yoru.ghost.\(accountId).")
        accounts[accountId] = settings
        accountsLock.unlock()
        let store = YoruSettingsStore.shared
        var known = store.string(accountsKey).split(separator: ",").map(String.init)
        if !known.contains("\(accountId)") {
            known.append("\(accountId)")
            store.setSilently(known.joined(separator: ","), accountsKey)
        }
        return settings
    }

    public static var active: [YoruGhostSettings] {
        if !YoruFlag.ghostPerAccount.isOn {
            return [shared]
        }
        return YoruSettingsStore.shared.string(accountsKey).split(separator: ",").compactMap { Int64($0) }.map { current(accountId: $0) }
    }

    private let store = YoruSettingsStore.shared
    private let prefix: String

    private init(prefix: String = "yoru.ghost.") {
        self.prefix = prefix
        self.store.register(defaults: [
            self.key(.ghostMode): false,
            self.key(.hideReadMessages): true,
            self.key(.hideReadStories): true,
            self.key(.hideOnline): true,
            self.key(.hideTyping): true,
            self.key(.automaticOffline): true,
            self.key(.markReadAfterAction): true,
            self.key(.useScheduledMessages): false,
            self.key(.sendWithoutSound): SendWithoutSound.never.rawValue,
            self.key(.suggestGhostModeBeforeViewingStory): false,
            self.key(.displayGhostStatus): true,
        ])
    }

    private func key(_ key: Keys) -> String {
        return self.prefix + key.rawValue
    }

    public func value(_ key: Keys) -> Bool {
        return self.store.bool(self.key(key))
    }

    public func set(_ key: Keys, _ value: Bool) {
        self.store.setBool(value, self.key(key))
    }

    public var isGhostModeActive: Bool {
        return self.value(.ghostMode)
    }

    public func setGhostModeActive(_ active: Bool) {
        self.set(.ghostMode, active)
    }

    public func applyFocus(_ active: Bool) {
        if !YoruFlag.ghostByFocus.isOn {
            return
        }
        let isAppliedKey = self.prefix + "focus.applied"
        let previousKey = self.prefix + "focus.previous"
        let isApplied = self.store.bool(isAppliedKey)
        if active && !isApplied {
            self.store.setBool(self.isGhostModeActive, previousKey)
            self.store.setBool(true, isAppliedKey)
            self.setGhostModeActive(true)
        } else if !active && isApplied {
            self.store.setBool(false, isAppliedKey)
            self.setGhostModeActive(self.store.bool(previousKey))
        }
    }

    public var suppressReadMessages: Bool {
        return self.isGhostModeActive && self.value(.hideReadMessages)
    }

    public var suppressStoryViews: Bool {
        return self.isGhostModeActive && self.value(.hideReadStories)
    }

    public var suppressOnlineStatus: Bool {
        return self.isGhostModeActive && self.value(.hideOnline)
    }

    public var suppressTyping: Bool {
        return self.isGhostModeActive && self.value(.hideTyping)
    }

    public var sendAutomaticOffline: Bool {
        return self.suppressOnlineStatus && self.value(.automaticOffline)
    }

    public var pulseOnlineOnSend: Bool {
        return self.suppressOnlineStatus && !self.useScheduledMessages
    }

    public var markReadAfterAction: Bool {
        get { return self.value(.markReadAfterAction) }
        set { self.set(.markReadAfterAction, newValue) }
    }

    public var useScheduledMessages: Bool {
        get { return self.isGhostModeActive && self.value(.useScheduledMessages) }
        set { self.set(.useScheduledMessages, newValue) }
    }

    public var suggestGhostModeBeforeViewingStory: Bool {
        get { return self.value(.suggestGhostModeBeforeViewingStory) }
        set { self.set(.suggestGhostModeBeforeViewingStory, newValue) }
    }

    public var displayGhostStatus: Bool {
        get { return self.value(.displayGhostStatus) }
        set { self.set(.displayGhostStatus, newValue) }
    }

    public var sendWithoutSound: SendWithoutSound {
        get { return SendWithoutSound(rawValue: self.store.int(self.key(.sendWithoutSound))) ?? .never }
        set { self.store.setInt(newValue.rawValue, self.key(.sendWithoutSound)) }
    }
}

public final class YoruGhostLastSeen: @unchecked Sendable {
    public static let shared = YoruGhostLastSeen()

    private static let key = "yoru.ghost.lastSeen"

    private let store = YoruSettingsStore.shared

    private init() {
    }

    public var timestamp: Int32 {
        let value = self.store.int(YoruGhostLastSeen.key)
        if value == 0 {
            return Int32(Date().timeIntervalSince1970)
        }
        return Int32(clamping: value)
    }

    public func recordNow() {
        self.store.setInt(Int(Date().timeIntervalSince1970), YoruGhostLastSeen.key)
    }
}
