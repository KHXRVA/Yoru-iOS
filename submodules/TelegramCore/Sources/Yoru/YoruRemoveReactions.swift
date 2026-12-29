import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi

private func yoruMessages(_ result: Api.messages.Messages) -> [Api.Message] {
    switch result {
    case let .channelMessages(data):
        return data.messages
    case let .messages(data):
        return data.messages
    case let .messagesSlice(data):
        return data.messages
    case .messagesNotModified:
        return []
    }
}

private func yoruMessageIdAndReactions(_ message: Api.Message) -> (id: Int32, hasMine: Bool) {
    let id: Int32
    let reactions: Api.MessageReactions?
    switch message {
    case let .message(data):
        id = data.id
        reactions = data.reactions
    case let .messageService(data):
        id = data.id
        reactions = data.reactions
    case let .messageEmpty(data):
        return (data.id, false)
    }
    guard let reactions, case let .messageReactions(data) = reactions else {
        return (id, false)
    }
    return (id, data.results.contains(where: { result in
        switch result {
        case let .reactionCount(count):
            return count.chosenOrder != nil
        }
    }))
}

public func yoruRemoveMyReactions(account: Account, peerId: PeerId) -> Signal<Int, NoError> {
    let network = account.network
    let stateManager = account.stateManager!

    func collect(inputPeer: Api.InputPeer, offsetId: Int32, found: [Int32]) -> Signal<[Int32], NoError> {
        return network.request(Api.functions.messages.getHistory(peer: inputPeer, offsetId: offsetId, offsetDate: 0, addOffset: 0, limit: 100, maxId: 0, minId: 0, hash: 0))
        |> map { yoruMessages($0) }
        |> `catch` { _ -> Signal<[Api.Message], NoError> in
            return .single([])
        }
        |> mapToSignal { messages -> Signal<[Int32], NoError> in
            let values = messages.map { yoruMessageIdAndReactions($0) }
            let updated = found + values.filter { $0.hasMine }.map { $0.id }
            guard messages.count >= 100, let minId = values.map({ $0.id }).min(), minId > 1 else {
                return .single(updated)
            }
            return collect(inputPeer: inputPeer, offsetId: minId, found: updated)
            |> delay(Double.random(in: 0.2 ... 0.4), queue: .mainQueue())
        }
    }

    func remove(inputPeer: Api.InputPeer, ids: [Int32], index: Int) -> Signal<Int, NoError> {
        if index >= ids.count {
            return .single(index)
        }
        let request = network.request(Api.functions.messages.sendReaction(flags: 0, peer: inputPeer, msgId: ids[index], reaction: nil))
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.Updates?, NoError> in
            return .single(nil)
        }
        |> mapToSignal { updates -> Signal<Int, NoError> in
            if let updates {
                stateManager.addUpdates(updates)
            }
            return .complete()
        }
        return .single(index)
        |> then(request)
        |> then(Signal<Int, NoError>.single(index + 1)
        |> delay(Double.random(in: 0.35 ... 0.65), queue: .mainQueue())
        |> mapToSignal { next -> Signal<Int, NoError> in
            return remove(inputPeer: inputPeer, ids: ids, index: next)
        })
    }

    return account.postbox.transaction { transaction -> Api.InputPeer? in
        return transaction.getPeer(peerId).flatMap { apiInputPeer($0) }
    }
    |> mapToSignal { inputPeer -> Signal<Int, NoError> in
        guard let inputPeer else {
            return .single(0)
        }
        return collect(inputPeer: inputPeer, offsetId: 0, found: [])
        |> mapToSignal { ids -> Signal<Int, NoError> in
            return remove(inputPeer: inputPeer, ids: ids, index: 0)
        }
    }
}
