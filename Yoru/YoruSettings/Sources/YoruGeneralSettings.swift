import Foundation

public enum YoruSendKind: String, CaseIterable {
    case sticker
    case gif
    case voice
    case round
}

public final class YoruGeneralSettings: @unchecked Sendable {
    public static let shared = YoruGeneralSettings()

    public static let voiceBitrates: [Int] = [32, 64, 128]
    public static let roundVideoSizes: [Int] = [60, 80, 100, 120]

    private static let disableAdsKey = "yoru.disableAds"
    private static let disableLinkWarningKey = "yoru.disableLinkWarning"
    private static let voiceBitrateKey = "yoru.voiceBitrate"
    private static let roundVideoSizeKey = "yoru.roundVideoSize"

    private let store = YoruSettingsStore.shared

    private init() {
        var defaults: [String: Any] = [
            YoruGeneralSettings.disableAdsKey: true,
            YoruGeneralSettings.disableLinkWarningKey: false,
            YoruGeneralSettings.voiceBitrateKey: 128,
            YoruGeneralSettings.roundVideoSizeKey: 100,
        ]
        for kind in YoruSendKind.allCases {
            defaults[YoruGeneralSettings.key(kind)] = false
        }
        self.store.register(defaults: defaults)
    }

    private static func key(_ kind: YoruSendKind) -> String {
        return "yoru.confirm.\(kind.rawValue)"
    }

    public func confirms(_ kind: YoruSendKind) -> Bool {
        return self.store.bool(YoruGeneralSettings.key(kind))
    }

    public func setConfirms(_ value: Bool, _ kind: YoruSendKind) {
        self.store.setBool(value, YoruGeneralSettings.key(kind))
    }

    public var disableAds: Bool {
        get { return self.store.bool(YoruGeneralSettings.disableAdsKey) }
        set { self.store.setBool(newValue, YoruGeneralSettings.disableAdsKey) }
    }

    public var disableLinkWarning: Bool {
        get { return self.store.bool(YoruGeneralSettings.disableLinkWarningKey) }
        set { self.store.setBool(newValue, YoruGeneralSettings.disableLinkWarningKey) }
    }

    public var voiceBitrate: Int {
        get { return min(max(self.store.int(YoruGeneralSettings.voiceBitrateKey), 32), 128) }
        set { self.store.setInt(newValue, YoruGeneralSettings.voiceBitrateKey) }
    }

    public var roundVideoSize: Int {
        get { return min(max(self.store.int(YoruGeneralSettings.roundVideoSizeKey), 60), 120) }
        set { self.store.setInt(newValue, YoruGeneralSettings.roundVideoSizeKey) }
    }
}
