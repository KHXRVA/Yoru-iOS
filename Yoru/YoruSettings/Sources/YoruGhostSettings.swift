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

    private static let keyPrefix = "yoru.ghost."

    private let store = YoruSettingsStore.shared

    private init() {
        self.store.register(defaults: [
            YoruGhostSettings.key(.ghostMode): false,
            YoruGhostSettings.key(.hideReadMessages): true,
            YoruGhostSettings.key(.hideReadStories): true,
            YoruGhostSettings.key(.hideOnline): true,
            YoruGhostSettings.key(.hideTyping): true,
            YoruGhostSettings.key(.automaticOffline): true,
            YoruGhostSettings.key(.markReadAfterAction): true,
            YoruGhostSettings.key(.useScheduledMessages): false,
            YoruGhostSettings.key(.sendWithoutSound): SendWithoutSound.never.rawValue,
            YoruGhostSettings.key(.suggestGhostModeBeforeViewingStory): false,
            YoruGhostSettings.key(.displayGhostStatus): true,
        ])
    }

    private static func key(_ key: Keys) -> String {
        return keyPrefix + key.rawValue
    }

    public func value(_ key: Keys) -> Bool {
        return self.store.bool(YoruGhostSettings.key(key))
    }

    public func set(_ key: Keys, _ value: Bool) {
        self.store.setBool(value, YoruGhostSettings.key(key))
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
        let isAppliedKey = YoruGhostSettings.keyPrefix + "focus.applied"
        let previousKey = YoruGhostSettings.keyPrefix + "focus.previous"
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
        get { return SendWithoutSound(rawValue: self.store.int(YoruGhostSettings.key(.sendWithoutSound))) ?? .never }
        set { self.store.setInt(newValue.rawValue, YoruGhostSettings.key(.sendWithoutSound)) }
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
