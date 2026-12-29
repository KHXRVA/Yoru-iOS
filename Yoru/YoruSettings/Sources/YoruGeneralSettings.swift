import Foundation

public final class YoruGeneralSettings: @unchecked Sendable {
    public static let shared = YoruGeneralSettings()

    private static let disableAdsKey = "yoru.disableAds"

    private let store = YoruSettingsStore.shared

    private init() {
        self.store.register(defaults: [
            YoruGeneralSettings.disableAdsKey: true,
        ])
    }

    public var disableAds: Bool {
        get { return self.store.bool(YoruGeneralSettings.disableAdsKey) }
        set { self.store.setBool(newValue, YoruGeneralSettings.disableAdsKey) }
    }
}
