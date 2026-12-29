import Foundation

public enum YoruMediaKind: String, CaseIterable {
    case photo
    case video
    case voice
    case round
    case gif
    case sticker
    case file
}

public final class YoruDeletedSettings: @unchecked Sendable {
    public static let shared = YoruDeletedSettings()

    public static let marks: [String] = ["\u{1F9F9}", "\u{1F5D1}", "\u{274C}", "\u{1F648}", ""]
    public static let limits: [Int] = [0, 100, 300, 500, 1024, 2048, 5120, 10240]
    public static let days: [Int] = [0, 7, 30, 90, 180, 365]

    private static let markKey = "yoru.deleted.mark"
    public static let editedMarks: [String?] = [nil, "\u{270E}", ""]

    private static let editedMarkKey = "yoru.edited.mark"
    private static let transparentKey = "yoru.deleted.transparent"
    private static let limitKey = "yoru.deleted.limit"
    private static let daysKey = "yoru.deleted.days"

    private let store = YoruSettingsStore.shared

    private init() {
        var defaults: [String: Any] = [
            YoruDeletedSettings.markKey: 0,
            YoruDeletedSettings.transparentKey: false,
            YoruDeletedSettings.limitKey: 0,
            YoruDeletedSettings.daysKey: 0,
        ]
        for kind in YoruMediaKind.allCases {
            defaults[YoruDeletedSettings.key(kind)] = true
        }
        self.store.register(defaults: defaults)
    }

    private static func key(_ kind: YoruMediaKind) -> String {
        return "yoru.deleted.media.\(kind.rawValue)"
    }

    public func saves(_ kind: YoruMediaKind) -> Bool {
        return self.store.bool(YoruDeletedSettings.key(kind))
    }

    public func setSaves(_ value: Bool, _ kind: YoruMediaKind) {
        self.store.setBool(value, YoruDeletedSettings.key(kind))
    }

    public var markIndex: Int {
        get { return min(max(self.store.int(YoruDeletedSettings.markKey), 0), YoruDeletedSettings.marks.count - 1) }
        set { self.store.setInt(newValue, YoruDeletedSettings.markKey) }
    }

    public var mark: String {
        return YoruDeletedSettings.marks[self.markIndex]
    }

    public var editedMarkIndex: Int {
        get { return min(max(self.store.int(YoruDeletedSettings.editedMarkKey), 0), YoruDeletedSettings.editedMarks.count - 1) }
        set { self.store.setInt(newValue, YoruDeletedSettings.editedMarkKey) }
    }

    public var editedMark: String? {
        return YoruDeletedSettings.editedMarks[self.editedMarkIndex]
    }

    public var isTransparent: Bool {
        get { return self.store.bool(YoruDeletedSettings.transparentKey) }
        set { self.store.setBool(newValue, YoruDeletedSettings.transparentKey) }
    }

    public var limitMegabytes: Int {
        get { return self.store.int(YoruDeletedSettings.limitKey) }
        set { self.store.setInt(newValue, YoruDeletedSettings.limitKey) }
    }

    public var keepDays: Int {
        get { return self.store.int(YoruDeletedSettings.daysKey) }
        set { self.store.setInt(newValue, YoruDeletedSettings.daysKey) }
    }
}
