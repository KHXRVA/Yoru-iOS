import Foundation
import SwiftSignalKit
import Postbox
internal import TelegramApi
import MtProtoKit

private let yoruWebPushTokenType: Int32 = 10

public func yoruRegisterWebPush(account: Account, token: String, otherAccountUserIds: [PeerId.Id], excludeMutedChats: Bool) -> Signal<Bool, NoError> {
    return account.network.request(Api.functions.account.registerDevice(flags: excludeMutedChats ? 1 : 0, tokenType: yoruWebPushTokenType, token: token, appSandbox: .boolFalse, secret: Buffer(data: Data()), otherUids: otherAccountUserIds.map({ $0._internalGetInt64Value() })))
    |> map { _ -> Bool in
        return true
    }
    |> `catch` { error -> Signal<Bool, NoError> in
        let text = error.errorDescription ?? ""
        return .single(!(text.hasPrefix("TOKEN_") || text.hasPrefix("WEBPUSH_")))
    }
}

public func yoruUnregisterWebPush(account: Account, token: String, otherAccountUserIds: [PeerId.Id]) -> Signal<Never, NoError> {
    return account.network.request(Api.functions.account.unregisterDevice(tokenType: yoruWebPushTokenType, token: token, otherUids: otherAccountUserIds.map({ $0._internalGetInt64Value() })))
    |> map { _ -> Bool in
        return true
    }
    |> `catch` { _ -> Signal<Bool, NoError> in
        return .single(false)
    }
    |> ignoreValues
}
