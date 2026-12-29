import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi
import MtProtoKit
import YoruSettings

public final class YoruBlockedPeers: @unchecked Sendable {
    public static let shared = YoruBlockedPeers()

    private let lock = NSLock()
    private var peerIds: [PeerId: Set<PeerId>] = [:]
    private var loading = Set<PeerId>()
    private let disposables = DisposableSet()

    private init() {
    }

    public func blockedPeerIds(account: Account) -> Set<PeerId> {
        self.lock.lock()
        if let value = self.peerIds[account.peerId] {
            self.lock.unlock()
            return value
        }
        let shouldLoad = self.loading.insert(account.peerId).inserted
        self.lock.unlock()
        if shouldLoad {
            self.load(account: account, offset: 0, collected: Set())
        }
        return Set()
    }

    func knownBlockedPeerIds(accountPeerId: PeerId) -> Set<PeerId> {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.peerIds[accountPeerId] ?? Set()
    }

    func update(accountPeerId: PeerId, peerId: PeerId, isBlocked: Bool) {
        self.lock.lock()
        guard var value = self.peerIds[accountPeerId] else {
            self.lock.unlock()
            return
        }
        if isBlocked {
            value.insert(peerId)
        } else {
            value.remove(peerId)
        }
        self.peerIds[accountPeerId] = value
        self.lock.unlock()
        YoruFilters.shared.notify()
    }

    private func load(account: Account, offset: Int32, collected: Set<PeerId>) {
        let limit: Int32 = 100
        self.disposables.add((account.network.request(Api.functions.contacts.getBlocked(flags: 0, offset: offset, limit: limit))
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.contacts.Blocked?, NoError> in
            return .single(nil)
        }
        |> deliverOnMainQueue).start(next: { [weak self, weak account] result in
            guard let self, let account else {
                return
            }
            var collected = collected
            var hasMore = false
            if let result {
                let blocked: [Api.PeerBlocked]
                switch result {
                case let .blocked(data):
                    blocked = data.blocked
                case let .blockedSlice(data):
                    blocked = data.blocked
                    hasMore = !data.blocked.isEmpty && Int(offset) + data.blocked.count < Int(data.count) && offset < 5000
                }
                for item in blocked {
                    switch item {
                    case let .peerBlocked(data):
                        collected.insert(data.peerId.peerId)
                    }
                }
            }
            if hasMore {
                self.load(account: account, offset: offset + limit, collected: collected)
            } else {
                self.lock.lock()
                self.peerIds[account.peerId] = collected
                self.loading.remove(account.peerId)
                self.lock.unlock()
                YoruFilters.shared.notify()
            }
        }))
    }
}
