import AppIntents
import Foundation
import YoruSettings

@available(iOS 16.0, *)
public struct YoruFocusFilter: SetFocusFilterIntent {
    public static let title: LocalizedStringResource = "Yoru Ghost Mode"
    public static let description: IntentDescription? = "Turns Ghost Mode on while this Focus is active."

    @Parameter(title: "Ghost Mode", default: false)
    public var ghostMode: Bool

    public init() {
    }

    public var displayRepresentation: DisplayRepresentation {
        return DisplayRepresentation(title: "Ghost Mode", subtitle: self.ghostMode ? "On" : "Off")
    }

    public func perform() async throws -> some IntentResult {
        for settings in YoruGhostSettings.active {
            settings.applyFocus(self.ghostMode)
        }
        return .result()
    }
}

@available(iOS 16.0, *)
public struct YoruToggleGhostIntent: AppIntent {
    public static let title: LocalizedStringResource = "Toggle Ghost Mode"
    public static let openAppWhenRun: Bool = false

    public init() {
    }

    public func perform() async throws -> some IntentResult {
        let settings = YoruGhostSettings.active
        let isActive = settings.contains(where: { $0.isGhostModeActive })
        for item in settings {
            item.setGhostModeActive(!isActive)
        }
        return .result()
    }
}

@available(iOS 17.0, *)
public struct YoruConnectIntent: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Keep Yoru Connected"
    public static let description: IntentDescription? = "Brings Yoru back online so that notifications arrive."
    public static let openAppWhenRun: Bool = false

    public init() {
    }

    public func perform() async throws -> some IntentResult {
        await YoruNotifySettings.shared.waitForConnection(seconds: 20.0)
        return .result()
    }
}
