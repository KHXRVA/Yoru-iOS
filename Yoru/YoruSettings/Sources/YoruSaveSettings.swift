import Foundation

public final class YoruSaveSettings: @unchecked Sendable {
    public static let shared = YoruSaveSettings()

    public enum Keys: String, CaseIterable {
        case saveDeletedMessages
        case saveMessagesHistory
        case saveForBots
        case saveReadDate
        case saveLocalOnline
        case saveInChannels
        case saveInComments
    }

    private static let keyPrefix = "yoru."

    private let store = YoruSettingsStore.shared

    private init() {
        self.store.register(defaults: [
            YoruSaveSettings.key(.saveDeletedMessages): true,
            YoruSaveSettings.key(.saveMessagesHistory): true,
            YoruSaveSettings.key(.saveForBots): false,
            YoruSaveSettings.key(.saveReadDate): true,
            YoruSaveSettings.key(.saveLocalOnline): true,
            YoruSaveSettings.key(.saveInChannels): true,
            YoruSaveSettings.key(.saveInComments): true,
        ])
    }

    private static func key(_ key: Keys) -> String {
        return keyPrefix + key.rawValue
    }

    public var saveDeletedMessages: Bool {
        get { return self.store.bool(YoruSaveSettings.key(.saveDeletedMessages)) }
        set { self.store.setBool(newValue, YoruSaveSettings.key(.saveDeletedMessages)) }
    }

    public var saveMessagesHistory: Bool {
        get { return self.store.bool(YoruSaveSettings.key(.saveMessagesHistory)) }
        set { self.store.setBool(newValue, YoruSaveSettings.key(.saveMessagesHistory)) }
    }

    public var saveLocalOnline: Bool {
        get { return self.store.bool(YoruSaveSettings.key(.saveLocalOnline)) }
        set { self.store.setBool(newValue, YoruSaveSettings.key(.saveLocalOnline)) }
    }

    public var saveForBots: Bool {
        get { return self.store.bool(YoruSaveSettings.key(.saveForBots)) }
        set { self.store.setBool(newValue, YoruSaveSettings.key(.saveForBots)) }
    }

    public var saveReadDate: Bool {
        get { return self.store.bool(YoruSaveSettings.key(.saveReadDate)) }
        set { self.store.setBool(newValue, YoruSaveSettings.key(.saveReadDate)) }
    }

    public var saveInChannels: Bool {
        get { return self.store.bool(YoruSaveSettings.key(.saveInChannels)) }
        set { self.store.setBool(newValue, YoruSaveSettings.key(.saveInChannels)) }
    }

    public var saveInComments: Bool {
        get { return self.store.bool(YoruSaveSettings.key(.saveInComments)) }
        set { self.store.setBool(newValue, YoruSaveSettings.key(.saveInComments)) }
    }
}
