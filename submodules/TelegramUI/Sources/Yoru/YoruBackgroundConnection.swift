import Foundation
import UIKit
import AVFAudio
import BackgroundTasks
import UserNotifications
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import AppLock
import LocalizedPeerData
import YoruSettings

private let yoruReminderId = "yoru_closed"
private let yoruReminderDelay: Double = 900.0
private let yoruReminderRefresh: Double = 240.0

let yoruRefreshTaskId = "yoru.refresh"

func yoruScheduleRefresh() {
    guard YoruNotifySettings.shared.keepsConnection else {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: yoruRefreshTaskId)
        return
    }
    let request = BGAppRefreshTaskRequest(identifier: yoruRefreshTaskId)
    request.earliestBeginDate = Date(timeIntervalSinceNow: yoruReminderDelay)
    try? BGTaskScheduler.shared.submit(request)
}

final class YoruRefresh {
    private let task: BGTask
    private var isFinished = false

    init(task: BGTask) {
        self.task = task
    }

    func run() {
        yoruScheduleRefresh()
        self.task.expirationHandler = {
            DispatchQueue.main.async {
                self.finish(false)
            }
        }
        self.check(attempts: 40)
    }

    private func finish(_ isSuccess: Bool) {
        if !self.isFinished {
            self.isFinished = true
            self.task.setTaskCompleted(success: isSuccess)
        }
    }

    private func check(attempts: Int) {
        let settings = YoruNotifySettings.shared
        if self.isFinished {
            return
        }
        if attempts == 0 || settings.isConnected || !settings.keepsConnection {
            self.finish(true)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.check(attempts: attempts - 1)
        }
    }
}

final class YoruBackgroundConnection {
    private let sharedContext: SharedAccountContext
    private let setKeepsConnection: (Bool) -> Void

    private var inForeground = true
    private var hasActiveAudioSession = false
    private var isKeepingConnection = false
    private var player: AVAudioPlayer?
    private var timer: Foundation.Timer?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var interruptionObserver: NSObjectProtocol?
    private var settingsObserver: NSObjectProtocol?
    private var reminderTime: Double?
    private let locationKeeper = YoruLocationKeeper()

    private let stateDisposable = MetaDisposable()
    private let messagesDisposable = MetaDisposable()

    init(sharedContext: SharedAccountContext, inForeground: Signal<Bool, NoError>, hasActiveAudioSession: Signal<Bool, NoError>, setKeepsConnection: @escaping (Bool) -> Void) {
        self.sharedContext = sharedContext
        self.setKeepsConnection = setKeepsConnection

        self.interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.updatePlayer()
        })
        self.settingsObserver = NotificationCenter.default.addObserver(forName: yoruSettingsDidChangeNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.update()
        })
        self.stateDisposable.set((combineLatest(queue: .mainQueue(), inForeground, hasActiveAudioSession)).start(next: { [weak self] inForeground, hasActiveAudioSession in
            guard let self else {
                return
            }
            self.inForeground = inForeground
            self.hasActiveAudioSession = hasActiveAudioSession
            self.update()
        }))

        self.messagesDisposable.set((sharedContext.activeAccountContexts
        |> mapToSignal { _, accounts, _ -> Signal<(AccountContext, Int, [([EngineRawMessage], Bool)]), NoError> in
            let signals = accounts.map { _, context, _ -> Signal<(AccountContext, Int, [([EngineRawMessage], Bool)]), NoError> in
                return context.account.stateManager.notificationMessages
                |> map { list in
                    return (context, accounts.count, list.map { ($0.0, $0.2) })
                }
            }
            return Signal { subscriber in
                let disposables = DisposableSet()
                for signal in signals {
                    disposables.add(signal.start(next: { value in
                        subscriber.putNext(value)
                    }))
                }
                return disposables
            }
        }
        |> deliverOnMainQueue).start(next: { [weak self] context, accountCount, list in
            guard let self, !self.inForeground, YoruNotifySettings.shared.keepsConnection else {
                return
            }
            for (messages, notify) in list where notify {
                if let message = messages.last {
                    self.show(context: context, message: message, accountCount: accountCount)
                }
            }
        }))
    }

    deinit {
        self.timer?.invalidate()
        if let interruptionObserver = self.interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        if let settingsObserver = self.settingsObserver {
            NotificationCenter.default.removeObserver(settingsObserver)
        }
        self.stateDisposable.dispose()
        self.messagesDisposable.dispose()
    }

    private func update() {
        let keepsConnection = !self.inForeground && YoruNotifySettings.shared.keepsConnection
        if keepsConnection && !self.isKeepingConnection {
            self.isKeepingConnection = true
            self.setKeepsConnection(true)
            self.timer = Foundation.Timer.scheduledTimer(withTimeInterval: 20.0, repeats: true, block: { [weak self] _ in
                self?.updatePlayer()
                self?.updateReminder()
            })
        } else if !keepsConnection && self.isKeepingConnection {
            self.isKeepingConnection = false
            self.timer?.invalidate()
            self.timer = nil
            self.setKeepsConnection(false)
        }
        self.updatePlayer()
        self.updateReminder()
        self.locationKeeper.update(isOn: YoruNotifySettings.shared.keepsConnection && YoruNotifySettings.shared.usesLocation, inBackground: !self.inForeground)
    }

    private func updateReminder() {
        let center = UNUserNotificationCenter.current()
        guard self.isKeepingConnection && YoruNotifySettings.shared.remindsWhenClosed else {
            if self.inForeground || self.reminderTime != nil {
                self.reminderTime = nil
                center.removePendingNotificationRequests(withIdentifiers: [yoruReminderId])
                center.removeDeliveredNotifications(withIdentifiers: [yoruReminderId])
            }
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        if let reminderTime = self.reminderTime, now - reminderTime < yoruReminderRefresh {
            return
        }
        self.reminderTime = now
        yoruScheduleRefresh()
        let content = UNMutableNotificationContent()
        content.title = "Yoru"
        content.body = yoruText("notify.closed", self.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode)
        center.add(UNNotificationRequest(identifier: yoruReminderId, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: yoruReminderDelay, repeats: false)), withCompletionHandler: nil)
    }

    private func updatePlayer() {
        if self.isKeepingConnection && !self.hasActiveAudioSession {
            if let player = self.player, player.isPlaying {
                return
            }
            self.beginBackgroundTask()
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
            if self.player == nil {
                self.player = try? AVAudioPlayer(data: yoruSilence())
                self.player?.numberOfLoops = -1
                self.player?.volume = 0.0
            }
            let isPlaying = self.player?.play() ?? false
            YoruNotifySettings.shared.isConnected = isPlaying
            if isPlaying {
                self.endBackgroundTask()
            }
        } else if let player = self.player {
            self.player = nil
            YoruNotifySettings.shared.isConnected = self.hasActiveAudioSession
            player.stop()
            self.endBackgroundTask()
            if !self.hasActiveAudioSession {
                try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            }
        }
    }

    private func beginBackgroundTask() {
        if self.backgroundTask != .invalid {
            return
        }
        self.backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "yoru-connection", expirationHandler: { [weak self] in
            self?.endBackgroundTask()
        })
    }

    private func endBackgroundTask() {
        if self.backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(self.backgroundTask)
            self.backgroundTask = .invalid
        }
    }

    private func show(context: AccountContext, message: EngineRawMessage, accountCount: Int) {
        let peerId = message.id.peerId
        if peerId == context.account.peerId || !message.flags.contains(.Incoming) {
            return
        }
        let isMuted = message.attributes.contains(where: { attribute in
            return (attribute as? NotificationInfoMessageAttribute)?.flags.contains(.muted) ?? false
        })
        let isLocked = (self.sharedContext.appLockContext as? AppLockContextImpl)?.isCurrentlyLocked ?? .single(false)
        let _ = (combineLatest(queue: .mainQueue(),
            isLocked |> take(1),
            context.engine.data.get(
                TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId),
                TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: peerId),
                TelegramEngine.EngineData.Item.NotificationSettings.Global()
            )
        )
        |> take(1)).start(next: { isLocked, data in
            let (accountPeer, settings, globalSettings) = data
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let strings = presentationData.strings
            let chatPeer = message.peers[peerId].flatMap { EnginePeer($0) }
            var category = "r"
            var showsPreviews = globalSettings.privateChats.displayPreviews
            var isGroup = false
            if case let .channel(channel) = chatPeer {
                if case .broadcast = channel.info {
                    category = "c"
                    showsPreviews = globalSettings.channels.displayPreviews
                } else {
                    category = "gr"
                    isGroup = true
                    showsPreviews = globalSettings.groupChats.displayPreviews
                }
            } else if case .legacyGroup = chatPeer {
                category = "gr"
                isGroup = true
                showsPreviews = globalSettings.groupChats.displayPreviews
            }
            switch settings.displayPreviews {
            case .show:
                showsPreviews = true
            case .hide:
                showsPreviews = false
            case .default:
                break
            }
            if peerId.namespace == Namespaces.Peer.SecretChat {
                showsPreviews = false
            }

            let content = UNMutableNotificationContent()
            if isLocked {
                content.title = "Yoru"
                content.body = yoruText("notify.message", strings.baseLanguageCode)
            } else {
                content.title = chatPeer?.displayTitle(strings: strings, displayOrder: presentationData.nameDisplayOrder) ?? "Yoru"
                if accountCount > 1, let accountPeer {
                    content.title += " \u{2192} " + accountPeer.compactDisplayTitle
                }
                if showsPreviews {
                    var body = descriptionStringForMessage(contentSettings: context.currentContentSettings.with { $0 }, message: EngineMessage(message), strings: strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: context.account.peerId).0.string
                    if isGroup, let author = message.author {
                        body = EnginePeer(author).compactDisplayTitle + ": " + body
                    }
                    content.body = body
                } else {
                    content.body = yoruText("notify.message", strings.baseLanguageCode)
                }
            }
            content.categoryIdentifier = category
            content.threadIdentifier = "peer_\(peerId.toInt64())"
            var userInfo: [AnyHashable: Any] = [
                "peerId": "\(peerId.toInt64())",
                "accountId": "\(context.account.id.int64)",
                "msg_id": "\(message.id.id)",
            ]
            if let threadId = message.threadId, let channel = message.peers[peerId] as? TelegramChannel, channel.flags.contains(.isForum) {
                userInfo["threadId"] = threadId
            }
            content.userInfo = userInfo
            let identifier = "yoru_\(context.account.id.int64)_\(peerId.toInt64())_\(message.id.id)"
            let add: (Bool) -> Void = { isSilent in
                if !isSilent {
                    content.sound = .default
                }
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil), withCompletionHandler: nil)
            }
            if !isMuted && YoruNotifyFirst.shared.isOn(peerId: peerId.toInt64()) {
                UNUserNotificationCenter.current().getDeliveredNotifications(completionHandler: { notifications in
                    let hasDelivered = notifications.contains(where: { ($0.request.content.userInfo["peerId"] as? String) == "\(peerId.toInt64())" })
                    DispatchQueue.main.async {
                        add(hasDelivered)
                    }
                })
            } else {
                add(isMuted)
            }
        })
    }
}

private func yoruSilence() -> Data {
    let sampleRate: UInt32 = 8000
    let length = sampleRate * 2
    var data = Data()
    let append: (UInt32, Int) -> Void = { value, count in
        for index in 0 ..< count {
            data.append(UInt8((value >> (8 * UInt32(index))) & 0xff))
        }
    }
    data.append(contentsOf: Array("RIFF".utf8))
    append(36 + length, 4)
    data.append(contentsOf: Array("WAVEfmt ".utf8))
    append(16, 4)
    append(1, 2)
    append(1, 2)
    append(sampleRate, 4)
    append(sampleRate * 2, 4)
    append(2, 2)
    append(16, 2)
    data.append(contentsOf: Array("data".utf8))
    append(length, 4)
    data.append(Data(count: Int(length)))
    return data
}
