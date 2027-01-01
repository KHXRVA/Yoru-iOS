import Foundation
import CoreLocation
import UserNotifications
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences
import AccountContext
import NewsFeedSupport
import SGSimpleSettings

let yoruSettingsStateDidChangeNotification = Notification.Name("YoruSettingsStateDidChange")

private final class YoruLocationAccess: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let changed: () -> Void

    init(changed: @escaping () -> Void) {
        self.changed = changed
        super.init()
        self.manager.delegate = self
    }

    var isAllowed: Bool {
        return self.manager.authorizationStatus == .authorizedAlways
    }

    var canAsk: Bool {
        return self.manager.authorizationStatus == .notDetermined
    }

    func ask() {
        self.manager.requestAlwaysAuthorization()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        self.changed()
    }
}

final class YoruSettingsState {
    private let disposables = DisposableSet()

    private(set) var calls = CallListSettings.defaultSettings
    private(set) var experimental = ExperimentalUISettings.defaultSettings
    private(set) var isNewsAvailable = false
    private(set) var areNotificationsAllowed = true
    private lazy var locationAccess = YoruLocationAccess(changed: { [weak self] in
        self?.notify()
    })

    init(context: AccountContext) {
        self.disposables.add((context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings, ApplicationSpecificSharedDataKeys.experimentalUISettings])
        |> deliverOnMainQueue).start(next: { [weak self] sharedData in
            guard let self else {
                return
            }
            self.calls = sharedData.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self) ?? CallListSettings.defaultSettings
            self.experimental = sharedData.entries[ApplicationSpecificSharedDataKeys.experimentalUISettings]?.get(ExperimentalUISettings.self) ?? ExperimentalUISettings.defaultSettings
            self.notify()
        }))
        self.disposables.add((combineLatest(queue: .mainQueue(),
            context.engine.data.subscribe(TelegramEngine.EngineData.Item.Configuration.App()),
            context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
        )).start(next: { [weak self] configuration, peer in
            guard let self else {
                return
            }
            self.isNewsAvailable = isNewsFeedEnabled(appConfiguration: configuration, isPremium: peer?.isPremium ?? false)
            self.notify()
        }))
        self.disposables.add((context.sharedContext.applicationBindings.applicationIsActive
        |> deliverOnMainQueue).start(next: { [weak self] isActive in
            if isActive {
                self?.updateNotificationAccess()
            }
        }))
    }

    deinit {
        self.disposables.dispose()
    }

    var isLocationAllowed: Bool {
        return self.locationAccess.isAllowed
    }

    func askForLocation() -> Bool {
        if !self.locationAccess.canAsk {
            return false
        }
        self.locationAccess.ask()
        return true
    }

    private func notify() {
        NotificationCenter.default.post(name: yoruSettingsStateDidChangeNotification, object: nil)
    }

    private func updateNotificationAccess() {
        UNUserNotificationCenter.current().getNotificationSettings(completionHandler: { settings in
            let isAllowed = settings.authorizationStatus != .denied
            DispatchQueue.main.async { [weak self] in
                guard let self, self.areNotificationsAllowed != isAllowed else {
                    return
                }
                self.areNotificationsAllowed = isAllowed
                self.notify()
            }
        })
    }
}
