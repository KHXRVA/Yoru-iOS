import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

public enum YoruSyncPost: Equatable {
    case packet(YoruSyncPacket, postIds: [Int32])
    case media(YoruSyncMediaHeader)
    case partial
    case unreadable
    case foreign
}

public final class YoruSyncCodec {
    private static let packetPrefix = "YORU1"
    private static let mediaPrefix = "YORU1M"
    private static let partSize = 2900
    private static let fileMagic = Data("YORUPKT1".utf8)
    private static let fileSuffix = ".yorusync"
    private static let fileIdSize = 12
    private static let maxFileSize: Int64 = 4 * 1024 * 1024

    private struct Parts {
        var values: [Int: Data] = [:]
        var postIds: [Int32] = []
    }

    private let key: YoruSyncKey
    private let symmetricKey: SymmetricKey
    private var parts: [String: Parts] = [:]

    public init(key: YoruSyncKey) {
        self.key = key
        self.symmetricKey = key.packetKey
    }

    private func associatedData(_ prefix: String, _ id: String) -> Data {
        return Data("\(prefix):\(id):\(self.key.accountId)".utf8)
    }

    private func seal<T: Encodable>(_ value: T, prefix: String, id: String, nonce: Data) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value), let nonce = try? AES.GCM.Nonce(data: nonce), let box = try? AES.GCM.seal(data, using: self.symmetricKey, nonce: nonce, authenticating: self.associatedData(prefix, id)) else {
            return nil
        }
        return box.combined
    }

    private func open<T: Decodable>(_ type: T.Type, _ data: Data, prefix: String, id: String) -> T? {
        guard let box = try? AES.GCM.SealedBox(combined: data), let plain = try? AES.GCM.open(box, using: self.symmetricKey, authenticating: self.associatedData(prefix, id)) else {
            return nil
        }
        return try? JSONDecoder().decode(type, from: plain)
    }

    public func encode(_ packet: YoruSyncPacket) -> [String] {
        return self.encode(packet, id: yoruSyncRandomId(), nonce: yoruSyncRandomData(12))
    }

    func encode(_ packet: YoruSyncPacket, id: String, nonce: Data) -> [String] {
        guard let data = self.seal(packet, prefix: YoruSyncCodec.packetPrefix, id: id, nonce: nonce) else {
            return []
        }
        let pieces = stride(from: 0, to: data.count, by: YoruSyncCodec.partSize).map { offset in
            return data.subdata(in: offset ..< min(offset + YoruSyncCodec.partSize, data.count))
        }
        return pieces.enumerated().map { index, piece in
            return "\(YoruSyncCodec.packetPrefix):\(id):\(index + 1):\(pieces.count):\(piece.yoruSyncBase64)"
        }
    }

    public func encodeFile(_ packet: YoruSyncPacket) -> (name: String, data: Data)? {
        return self.encodeFile(packet, id: yoruSyncRandomId(), nonce: yoruSyncRandomData(12))
    }

    func encodeFile(_ packet: YoruSyncPacket, id: String, nonce: Data) -> (name: String, data: Data)? {
        guard id.utf8.count == YoruSyncCodec.fileIdSize, let data = self.seal(packet, prefix: YoruSyncCodec.packetPrefix, id: id, nonce: nonce) else {
            return nil
        }
        return (id + YoruSyncCodec.fileSuffix, YoruSyncCodec.fileMagic + Data(id.utf8) + data)
    }

    public static func isPacketFile(name: String?, size: Int64?) -> Bool {
        return name?.hasSuffix(self.fileSuffix) == true && (size ?? 0) <= self.maxFileSize
    }

    public func decodeFile(_ data: Data, postId: Int32) -> YoruSyncPost {
        let headerSize = YoruSyncCodec.fileMagic.count + YoruSyncCodec.fileIdSize
        guard data.count > headerSize, data.prefix(YoruSyncCodec.fileMagic.count) == YoruSyncCodec.fileMagic else {
            return .foreign
        }
        let id = String(decoding: data.dropFirst(YoruSyncCodec.fileMagic.count).prefix(YoruSyncCodec.fileIdSize), as: UTF8.self)
        guard let packet = self.open(YoruSyncPacket.self, Data(data.dropFirst(headerSize)), prefix: YoruSyncCodec.packetPrefix, id: id), packet.v == 1 else {
            return .unreadable
        }
        return .packet(packet, postIds: [postId])
    }

    public func encode(_ header: YoruSyncMediaHeader) -> String? {
        return self.encode(header, id: yoruSyncRandomId(), nonce: yoruSyncRandomData(12))
    }

    func encode(_ header: YoruSyncMediaHeader, id: String, nonce: Data) -> String? {
        return self.seal(header, prefix: YoruSyncCodec.mediaPrefix, id: id, nonce: nonce).flatMap { "\(YoruSyncCodec.mediaPrefix):\(id):\($0.yoruSyncBase64)" }
    }

    public func decode(_ text: String, postId: Int32) -> YoruSyncPost {
        let fields = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ":")
        if fields.count == 3, fields[0] == YoruSyncCodec.mediaPrefix {
            guard let data = Data(yoruSyncBase64: fields[2]), let header = self.open(YoruSyncMediaHeader.self, data, prefix: YoruSyncCodec.mediaPrefix, id: fields[1]), header.v == 1 else {
                return .unreadable
            }
            return .media(header)
        }
        guard fields.count == 5, fields[0] == YoruSyncCodec.packetPrefix else {
            return .foreign
        }
        guard let index = Int(fields[2]), let count = Int(fields[3]), count >= 1, count <= 1000, index >= 1, index <= count, let data = Data(yoruSyncBase64: fields[4]) else {
            return .unreadable
        }
        let id = fields[1]
        var parts = self.parts[id] ?? Parts()
        parts.values[index] = data
        if !parts.postIds.contains(postId) {
            parts.postIds.append(postId)
        }
        if parts.values.count < count {
            self.parts[id] = parts
            return .partial
        }
        self.parts[id] = nil
        var combined = Data()
        for i in 1 ... count {
            guard let value = parts.values[i] else {
                return .unreadable
            }
            combined.append(value)
        }
        guard let packet = self.open(YoruSyncPacket.self, combined, prefix: YoruSyncCodec.packetPrefix, id: id), packet.v == 1 else {
            return .unreadable
        }
        return .packet(packet, postIds: parts.postIds.sorted())
    }
}

public enum YoruSyncMediaCipher {
    private static let magic = Data("YORUMED1".utf8)
    private static let saltSize = 32
    private static let tagSize = 16
    private static let chunkSize = 1024 * 1024

    private static func nonce(index: UInt64, isLast: Bool) -> Data {
        var data = Data(count: 3)
        for shift in stride(from: 56, through: 0, by: -8) {
            data.append(UInt8((index >> UInt64(shift)) & 0xff))
        }
        data.append(isLast ? 1 : 0)
        return data
    }

    private static func read(_ handle: FileHandle, count: Int) -> Data? {
        var result = Data()
        while result.count < count {
            guard let piece = try? handle.read(upToCount: count - result.count), !piece.isEmpty else {
                break
            }
            result.append(piece)
        }
        return result
    }

    private static func size(_ path: String) -> Int64? {
        return ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber)?.int64Value
    }

    public static func encrypt(source: String, target: String, key: YoruSyncKey) -> Bool {
        return self.encrypt(source: source, target: target, key: key, salt: yoruSyncRandomData(self.saltSize))
    }

    static func encrypt(source: String, target: String, key: YoruSyncKey, salt: Data) -> Bool {
        guard let size = self.size(source), let input = FileHandle(forReadingAtPath: source), FileManager.default.createFile(atPath: target, contents: self.magic + salt), let output = FileHandle(forWritingAtPath: target) else {
            return false
        }
        defer {
            try? input.close()
            try? output.close()
        }
        let mediaKey = key.mediaKey(salt: salt)
        do {
            try output.seekToEnd()
            var remaining = size
            var index: UInt64 = 0
            while true {
                let count = Int(min(remaining, Int64(self.chunkSize)))
                let isLast = remaining <= Int64(self.chunkSize)
                let isWritten = try autoreleasepool { () -> Bool in
                    guard let chunk = self.read(input, count: count), chunk.count == count else {
                        return false
                    }
                    let box = try AES.GCM.seal(chunk, using: mediaKey, nonce: AES.GCM.Nonce(data: self.nonce(index: index, isLast: isLast)))
                    try output.write(contentsOf: box.ciphertext + box.tag)
                    return true
                }
                if !isWritten {
                    return false
                }
                remaining -= Int64(count)
                index += 1
                if isLast {
                    return true
                }
            }
        } catch {
            return false
        }
    }

    public static func decrypt(source: String, target: String, key: YoruSyncKey) -> Bool {
        guard let size = self.size(source), let input = FileHandle(forReadingAtPath: source), FileManager.default.createFile(atPath: target, contents: nil), let output = FileHandle(forWritingAtPath: target) else {
            return false
        }
        defer {
            try? input.close()
            try? output.close()
        }
        let headerSize = self.magic.count + self.saltSize
        guard let header = self.read(input, count: headerSize), header.count == headerSize, header.prefix(self.magic.count) == self.magic else {
            return false
        }
        let mediaKey = key.mediaKey(salt: Data(header.suffix(self.saltSize)))
        var remaining = size - Int64(headerSize)
        var index: UInt64 = 0
        do {
            while true {
                let count = Int(min(remaining, Int64(self.chunkSize + self.tagSize)))
                let isLast = remaining <= Int64(self.chunkSize + self.tagSize)
                let isWritten = try autoreleasepool { () -> Bool in
                    guard count >= self.tagSize, let chunk = self.read(input, count: count), chunk.count == count else {
                        return false
                    }
                    let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: self.nonce(index: index, isLast: isLast)), ciphertext: chunk.prefix(count - self.tagSize), tag: chunk.suffix(self.tagSize))
                    try output.write(contentsOf: AES.GCM.open(box, using: mediaKey))
                    return true
                }
                if !isWritten {
                    return false
                }
                remaining -= Int64(count)
                index += 1
                if isLast {
                    return true
                }
            }
        } catch {
            return false
        }
    }
}

#if !canImport(ObjectiveC)
private func autoreleasepool<T>(_ body: () throws -> T) rethrows -> T {
    return try body()
}
#endif
