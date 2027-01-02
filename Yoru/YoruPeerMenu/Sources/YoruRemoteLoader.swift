import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import YoruSettings
import YoruSync

private let yoruRemoteInterval: Double = 60.0 * 60.0
private let yoruRemoteRetryInterval: Double = 5.0 * 60.0
private let yoruRemoteSoonInterval: Double = 60.0

public final class YoruRemoteLoader {
    public static let shared = YoruRemoteLoader()

    private weak var context: AccountContext?
    private let disposable = MetaDisposable()
    private var timer: SwiftSignalKit.Timer?
    private var nextRequest: Double = 0.0
    private var lastRequest: Double = 0.0

    private init() {
    }

    public func attach(context: AccountContext) {
        self.context = context
        YoruRemote.shared.addAccount(context.account.peerId.id._internalGetInt64Value())
        if yoruDemoEnabled || self.timer != nil {
            return
        }
        let timer = SwiftSignalKit.Timer(timeout: 10.0, repeat: true, completion: { [weak self] in
            self?.check()
        }, queue: .mainQueue())
        self.timer = timer
        timer.start()
    }

    public func askSoon() {
        if CFAbsoluteTimeGetCurrent() >= self.lastRequest + yoruRemoteSoonInterval {
            self.nextRequest = 0.0
            self.check()
        }
    }

    private func check() {
        let now = CFAbsoluteTimeGetCurrent()
        guard let context = self.context, now >= self.nextRequest, UIApplication.shared.applicationState == .active else {
            return
        }
        self.lastRequest = now
        self.nextRequest = now + yoruRemoteRetryInterval
        self.request(engine: context.engine, bots: YoruRemote.shared.bots)
    }

    private func request(engine: TelegramEngine, bots: [String]) {
        guard let name = bots.first else {
            return
        }
        self.disposable.set((yoruRequestRemote(engine: engine, name: name)
        |> deliverOnMainQueue).start(next: { [weak self] texts in
            guard let self else {
                return
            }
            let now = Int(Date().timeIntervalSince1970)
            if let answer = yoruOpenRemote(texts, now: now, minCertificate: YoruRemote.shared.certificate), YoruRemote.shared.update(answer.body, certificate: answer.certificate) {
                self.nextRequest = CFAbsoluteTimeGetCurrent() + yoruRemoteInterval
            } else {
                self.request(engine: engine, bots: Array(bots.dropFirst()))
            }
        }))
    }
}

private func yoruRequestRemote(engine: TelegramEngine, name: String) -> Signal<[String], NoError> {
    return engine.peers.resolvePeerByName(name: name, referrer: nil)
    |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
        switch result {
        case .progress:
            return .complete()
        case let .result(peer):
            return .single(peer)
        }
    }
    |> take(1)
    |> mapToSignal { peer -> Signal<[String], NoError> in
        guard let peer, case .user = peer else {
            return .single([])
        }
        return engine.messages.requestChatContextResults(botId: peer.id, peerId: peer.id, query: yoruRemoteQuery, offset: "")
        |> `catch` { _ -> Signal<RequestChatContextResultsResult?, NoError> in
            return .single(nil)
        }
        |> take(1)
        |> map { result -> [String] in
            return (result?.results.results ?? []).compactMap { item in
                if case let .text(text, _, _, _, _, _) = item.message {
                    return text
                }
                return nil
            }
        }
    }
}
