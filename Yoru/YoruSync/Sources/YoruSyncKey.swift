import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

public struct YoruSyncKey: Equatable {
    private static let prefix = "yoru-sync"

    public let accountId: Int64
    public let channelId: Int64
    public let accessHash: Int64
    public let secret: Data

    public init(accountId: Int64, channelId: Int64, accessHash: Int64, secret: Data) {
        self.accountId = accountId
        self.channelId = channelId
        self.accessHash = accessHash
        self.secret = secret
    }

    public init(accountId: Int64, channelId: Int64, accessHash: Int64) {
        self.init(accountId: accountId, channelId: channelId, accessHash: accessHash, secret: yoruSyncRandomData(32))
    }

    public init?(text: String) {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ":")
        guard parts.count == 6, parts[0] == YoruSyncKey.prefix, parts[1] == "1", let accountId = Int64(parts[2]), let channelId = Int64(parts[3]), let accessHash = Int64(parts[4]), let secret = Data(yoruSyncBase64: parts[5]), secret.count == 32 else {
            return nil
        }
        self.init(accountId: accountId, channelId: channelId, accessHash: accessHash, secret: secret)
    }

    public var text: String {
        return "\(YoruSyncKey.prefix):1:\(self.accountId):\(self.channelId):\(self.accessHash):\(self.secret.yoruSyncBase64)"
    }

    var packetKey: SymmetricKey {
        return self.derive(salt: Data(), info: "yoru sync packet")
    }

    func mediaKey(salt: Data) -> SymmetricKey {
        return self.derive(salt: salt, info: "yoru sync media")
    }

    private func derive(salt: Data, info: String) -> SymmetricKey {
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: self.secret), salt: salt, info: Data(info.utf8), outputByteCount: 32)
    }
}

public func yoruSyncRandomData(_ count: Int) -> Data {
    var generator = SystemRandomNumberGenerator()
    return Data((0 ..< count).map { _ in UInt8.random(in: UInt8.min ... UInt8.max, using: &generator) })
}

public func yoruSyncRandomId() -> String {
    return yoruSyncRandomData(9).yoruSyncBase64
}

extension Data {
    var yoruSyncBase64: String {
        return self.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    init?(yoruSyncBase64 text: String) {
        var value = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while value.count % 4 != 0 {
            value.append("=")
        }
        self.init(base64Encoded: value)
    }
}
