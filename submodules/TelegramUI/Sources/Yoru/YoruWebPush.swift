import Foundation
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences
import AccountContext
import YoruSettings

private let yoruWebPushQuietDelay: Double = 10.0

final class YoruWebPush {
    private let updates = ValuePromise<Bool>(true, ignoreRepeated: false)
    private let disposable = MetaDisposable()
    private var observers: [NSObjectProtocol] = []

    init(sharedContext: SharedAccountContext, isActive: Signal<Bool, NoError>) {
        for name in [yoruSettingsDidChangeNotification, YoruRemote.didChangeNotification] {
            self.observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: { [weak self] _ in
                self?.updates.set(true)
            }))
        }
        let token = self.updates.get()
        |> map { _ -> String? in
            return YoruNotifySettings.shared.chosenToken
        }
        |> distinctUntilChanged
        let isQuiet = isActive
        |> mapToSignal { isActive -> Signal<Bool, NoError> in
            if isActive {
                return .single(true) |> delay(yoruWebPushQuietDelay, queue: .mainQueue())
            } else {
                return .single(false)
            }
        }
        |> distinctUntilChanged
        let forAllAccounts = sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.inAppNotificationSettings])
        |> map { sharedData -> Bool in
            let settings = sharedData.entries[ApplicationSpecificSharedDataKeys.inAppNotificationSettings]?.get(InAppNotificationSettings.self) ?? InAppNotificationSettings.defaultSettings
            return settings.displayNotificationsFromAllAccounts
        }
        |> distinctUntilChanged
        self.disposable.set((combineLatest(queue: .mainQueue(), token, isQuiet, forAllAccounts, sharedContext.activeAccountContexts)
        |> mapToSignal { token, isQuiet, forAllAccounts, accounts -> Signal<(String, Bool), NoError> in
            return yoruApplyWebPush(token: token, isQuiet: isQuiet, primary: accounts.primary, accounts: accounts.accounts.map { $0.1 }, forAllAccounts: forAllAccounts)
        }
        |> deliverOnMainQueue).start(next: { token, isAccepted in
            YoruNotifySettings.shared.setRejected(isAccepted ? nil : token)
        }))
    }

    deinit {
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
        self.disposable.dispose()
    }
}

private func yoruApplyWebPush(token: String?, isQuiet: Bool, primary: AccountContext?, accounts: [AccountContext], forAllAccounts: Bool) -> Signal<(String, Bool), NoError> {
    let settings = YoruNotifySettings.shared
    let previous = settings.registeredToken
    if accounts.isEmpty || (token == nil && previous.isEmpty) {
        return .complete()
    }
    let userIds = accounts.map { $0.account.peerId.id }
    func others(_ context: AccountContext) -> [EnginePeer.Id.Id] {
        return userIds.filter { $0 != context.account.peerId.id }
    }
    func removal(_ token: String, _ contexts: [AccountContext]) -> Signal<Never, NoError> {
        return combineLatest(contexts.map { context in
            return yoruUnregisterWebPush(account: context.account, token: token, otherAccountUserIds: others(context))
            |> map { _ -> Bool in }
            |> then(.single(true))
        })
        |> ignoreValues
    }
    var cleanup: Signal<Never, NoError> = .complete()
    if !previous.isEmpty && previous != token {
        cleanup = removal(previous, accounts)
        |> afterCompleted {
            if settings.registeredToken == previous {
                settings.registeredToken = ""
            }
        }
    }
    guard let token else {
        return cleanup |> map { _ -> (String, Bool) in }
    }
    if isQuiet {
        return (cleanup |> then(removal(token, accounts))) |> map { _ -> (String, Bool) in }
    }
    let listening = forAllAccounts ? accounts : accounts.filter { $0 === primary }
    let silent = forAllAccounts ? [] : accounts.filter { $0 !== primary }
    var registration: Signal<(String, Bool), NoError> = .complete()
    if !listening.isEmpty {
        registration = combineLatest(listening.map { context in
            return yoruRegisterWebPush(account: context.account, token: token, otherAccountUserIds: forAllAccounts ? others(context) : [], excludeMutedChats: true)
        })
        |> map { results -> (String, Bool) in
            settings.registeredToken = token
            return (token, !results.contains(false))
        }
    }
    var silence: Signal<(String, Bool), NoError> = .complete()
    if !silent.isEmpty {
        silence = removal(token, silent) |> map { _ -> (String, Bool) in }
    }
    return registration |> then(cleanup |> map { _ -> (String, Bool) in }) |> then(silence)
}
