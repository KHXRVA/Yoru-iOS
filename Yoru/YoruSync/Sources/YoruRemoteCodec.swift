import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

public let yoruRemoteQuery = "yoru1"

private let yoruRemoteRoot = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEx0N5DKPtaJ1RfsdbIW/ixRbmdagw9WntkpaywkoVks49FO6UIm65aPJumYrXetgHdRdWXHxiN+E/dj1aAXGLfg=="

public struct YoruRemoteAnswer: Equatable {
    public let body: Data
    public let certificate: Int
}

private struct YoruRemoteCertificate: Decodable {
    let k: String
    let n: Int
    let u: Int
}

public func yoruOpenRemote(_ texts: [String], now: Int, minCertificate: Int) -> YoruRemoteAnswer? {
    return yoruOpenRemote(texts, root: yoruRemoteRoot, now: now, minCertificate: minCertificate)
}

func yoruOpenRemote(_ texts: [String], root: String, now: Int, minCertificate: Int) -> YoruRemoteAnswer? {
    var parts: [Int: Substring] = [:]
    var total = 0
    for text in texts {
        guard let colon = text.firstIndex(of: ":") else {
            return nil
        }
        let place = text[..<colon].split(separator: "/").compactMap { Int($0) }
        guard place.count == 2, place[0] >= 1, place[0] <= place[1], place[1] <= 50 else {
            return nil
        }
        parts[place[0]] = text[text.index(after: colon)...]
        total = place[1]
    }
    guard total > 0, parts.count == total else {
        return nil
    }
    let joined = (1 ... total).compactMap { parts[$0] }.joined()
    let seal = SymmetricKey(data: SHA256.hash(data: Data("yoru remote settings 1".utf8)))
    guard let data = Data(base64Encoded: joined), let box = try? AES.GCM.SealedBox(combined: data), let opened = try? AES.GCM.open(box, using: seal) else {
        return nil
    }
    let plain = [UInt8](opened)
    guard plain.starts(with: Array("YR1".utf8)) else {
        return nil
    }
    var offset = 3
    var fields: [Data] = []
    for _ in 0 ..< 3 {
        guard plain.count >= offset + 2 else {
            return nil
        }
        let size = Int(plain[offset]) << 8 | Int(plain[offset + 1])
        offset += 2
        guard plain.count >= offset + size else {
            return nil
        }
        fields.append(Data(plain[offset ..< offset + size]))
        offset += size
    }
    let body = Data(plain[offset...])
    guard yoruVerifyRemote(key: root, prefix: "yoru cert 1\n", data: fields[0], signature: fields[1]), let certificate = try? JSONDecoder().decode(YoruRemoteCertificate.self, from: fields[0]) else {
        return nil
    }
    guard certificate.u > now, certificate.n >= minCertificate, yoruVerifyRemote(key: certificate.k, prefix: "yoru body 1\n", data: body, signature: fields[2]) else {
        return nil
    }
    return YoruRemoteAnswer(body: body, certificate: certificate.n)
}

private func yoruVerifyRemote(key: String, prefix: String, data: Data, signature: Data) -> Bool {
    guard let key = Data(base64Encoded: key), let publicKey = try? P256.Signing.PublicKey(derRepresentation: key), let signature = try? P256.Signing.ECDSASignature(derRepresentation: signature) else {
        return false
    }
    return publicKey.isValidSignature(signature, for: Data(prefix.utf8) + data)
}
