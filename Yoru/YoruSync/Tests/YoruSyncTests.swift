import XCTest
import Foundation
@testable import YoruSync

private let keyText = "yoru-sync:1:777:1234567890:-5:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"
private let packetText = "YORU1:AAAAAAAAAAAA:1:1:AAECAwQFBgcICQoLNoIy8qIBuTAcWF3xziHQvrZF4MyH1_2T9h_yR9wMiO_xJZEx0x80ZHSozR8xK2ejcYFuF07mSF_DnxFe4bkJXSmR-Clbua0m50VBoavMSQLfxuiAVUCIM1dTVyllF5LtHJHO6uIls8zJym4mtiqEOBaZUg6JtDHTr6yOJ1G_SUozN5Vmh0WKrV7dZV788IoYBq_CgPjapk-nkccNv9dHMUfNbiOhKccR_BD0u5l-DehnzCLJqSa1rtRo0lSgscTon7EO2hblA6izTYqYtpMYrcvyIzRA5E6oZtxBJvIFDMhv9Svf"
private let packetFile = "WU9SVVBLVDFBQUFBQUFBQUFBQUEAAQIDBAUGBwgJCgs2gjLyogG5MBxYXfHOIdC+tkXgzIfX/ZP2H/JH3AyI7/ElkTHTHzRkdKjNHzErZ6NxgW4XTuZIX8OfEV7huQldKZH4KVu5rSbnRUGhq8xJAt/G6IBVQIgzV1NXKWUXku0ckc7q4iWzzMnKbia2KoQ4FplSDom0MdOvrI4nUb9JSjM3lWaHRYqtXt1lXvzwihgGr8KA+NqmT6eRxw2/10cxR81uI6EpxxH8EPS7mX4N6GfMIsmpJrWu1GjSVKCxxOifsQ7aFuUDqLNNipi2kxity/IjNEDkTqhm3EEm8gUMyG/1K98="
private let mediaText = "YORU1M:AAAAAAAAAAAA:AAECAwQFBgcICQoLNoI14qYBuSdUH0_Vmi_I9_AatPiRyeXBohHqb85UjqWqYIMn0xwibGf5-vxzBzJ8Iz_ymQZ1yWXOLA"
private let smallFile = "594f52554d4544310909090909090909090909090909090909090909090909090909090909090909ee89075a70ea77289616b74977fca61d2fcebd878810d1245f47"
private let emptyFile = "594f52554d4544310909090909090909090909090909090909090909090909090909090909090909b6295b7332ea22126252f8b67ae340ac"

private final class Channel {
    var posts: [Int32: String] = [:]
    var nextId: Int32 = 1
    var time: Int32 = 0

    func post(_ text: String) {
        self.posts[self.nextId] = text
        self.nextId += 1
    }

    func post(file: Data) {
        self.post("file:" + file.base64EncodedString())
    }
}

private final class Client {
    let codec: YoruSyncCodec
    var state: YoruSyncState
    var applied: [YoruSyncEvent] = []
    var files: Set<String> = []
    var uploadCount = 0

    init(_ dev: String, key: YoruSyncKey) {
        self.codec = YoruSyncCodec(key: key)
        self.state = YoruSyncState(dev: dev)
    }

    func step(_ channel: Channel, now: Double) {
        self.state.expire(now: now)
        var needs: [(String, String)] = []
        for (id, text) in channel.posts.sorted(by: { $0.key < $1.key }) where id > self.state.cursor && !self.state.isProcessed(id) {
            let content: YoruSyncPost
            if text.hasPrefix("file:") {
                content = self.codec.decodeFile(Data(base64Encoded: String(text.dropFirst(5)))!, postId: id)
            } else {
                content = self.codec.decode(text, postId: id)
            }
            switch content {
            case let .packet(packet, postIds):
                for event in self.state.receive(packet, postIds: postIds, now: now) {
                    self.applied.append(event)
                    if event.media?.has == true, let key = event.messageKey, !self.files.contains(key) {
                        needs.append((key, packet.dev))
                    }
                }
                self.state.finish(postIds)
            case let .media(header):
                if self.state.receive(header, postId: id, time: Int32(now), now: now) {
                    self.files.insert(header.k)
                    self.state.finish([id])
                }
            case .partial, .unreadable:
                self.state.waiting(id, time: Int32(now))
            case .foreign:
                self.state.passed(id)
            }
        }
        for (key, dev) in needs {
            self.state.request(key, from: dev, now: now)
        }
        if let packet = self.state.nextPacket(name: self.state.dev, os: "test", now: now) {
            channel.post(file: self.codec.encodeFile(packet)!.data)
            self.state.sent(packet, now: now)
        }
        for key in self.state.readyUploads(now: now) where self.files.contains(key) {
            if let text = self.codec.encode(YoruSyncMediaHeader(dev: self.state.dev, k: key, size: 1)) {
                channel.post(text)
                self.uploadCount += 1
            }
            self.state.uploaded(key)
        }
        let removable = self.state.removablePosts(now: now)
        for id in removable {
            channel.posts[id] = nil
        }
        self.state.removed(removable)
        self.state = (try? JSONDecoder().decode(YoruSyncState.self, from: JSONEncoder().encode(self.state))) ?? self.state
    }
}

private func deleted(_ id: Int32, text: String = "text", media: Bool = false) -> YoruSyncEvent {
    var event = YoruSyncEvent(kind: .deleted, chat: "u42", id: id)
    event.text = text
    if media {
        event.media = YoruSyncMedia(kind: .photo, size: 1)
        event.media?.has = true
    }
    return event
}

final class YoruSyncTests: XCTestCase {
    private let key = YoruSyncKey(text: keyText)!

    private func run(_ clients: [Client], _ channel: Channel, from start: Double, seconds: Int) -> Double {
        for second in 0 ..< seconds {
            for client in clients {
                client.step(channel, now: start + Double(second))
            }
        }
        return start + Double(seconds)
    }

    private func hello(_ clients: [Client], _ channel: Channel, now: Double) -> Double {
        for client in clients {
            let packet = YoruSyncPacket(dev: client.state.dev, name: client.state.dev, os: "test", time: Int32(now), cur: 0, ev: [])
            client.codec.encode(packet).forEach { channel.post($0) }
        }
        return self.run(clients, channel, from: now, seconds: 3)
    }

    func testVectors() {
        XCTAssertEqual(self.key.text, keyText)
        XCTAssertNil(YoruSyncKey(text: "yoru-sync:1:777:5:6:AAEC"))
        let link = URL(string: keyText)
        XCTAssertEqual(link?.scheme, "yoru-sync")
        XCTAssertEqual(link.flatMap { YoruSyncKey(text: $0.absoluteString) }, self.key)
        let codec = YoruSyncCodec(key: self.key)
        guard case let .packet(packet, postIds) = codec.decode(packetText, postId: 9) else {
            return XCTFail("packet")
        }
        XCTAssertEqual(postIds, [9])
        XCTAssertEqual(packet.ev.first?.text, "\u{43f}\u{440}\u{438}\u{432}\u{435}\u{442} https://x.y/z")
        XCTAssertEqual(codec.encode(packet, id: "AAAAAAAAAAAA", nonce: Data(0 ..< 12)), [packetText])
        let file = codec.encodeFile(packet, id: "AAAAAAAAAAAA", nonce: Data(0 ..< 12))
        XCTAssertEqual(file?.name, "AAAAAAAAAAAA.yorusync")
        XCTAssertEqual(file?.data.base64EncodedString(), packetFile)
        XCTAssertEqual(codec.decodeFile(Data(base64Encoded: packetFile)!, postId: 9), .packet(packet, postIds: [9]))
        XCTAssertEqual(codec.decodeFile(Data("YORUPKT1AAAAAAAAAAAAbroken".utf8), postId: 9), .unreadable)
        XCTAssertEqual(codec.decodeFile(Data("something else, not a packet".utf8), postId: 9), .foreign)
        XCTAssertTrue(YoruSyncCodec.isPacketFile(name: "AAAAAAAAAAAA.yorusync", size: 300) && !YoruSyncCodec.isPacketFile(name: "AAAAAAAAAAAA.yoru", size: 300) && !YoruSyncCodec.isPacketFile(name: nil, size: 300) && !YoruSyncCodec.isPacketFile(name: "a.yorusync", size: 5_000_000))
        XCTAssertEqual(codec.decode(mediaText, postId: 1), .media(YoruSyncMediaHeader(dev: "devA", k: "u42:7", size: 10)))
        XCTAssertEqual(codec.encode(YoruSyncMediaHeader(dev: "devA", k: "u42:7", size: 10), id: "AAAAAAAAAAAA", nonce: Data(0 ..< 12)), mediaText)
        let other = YoruSyncCodec(key: YoruSyncKey(accountId: 778, channelId: 1, accessHash: 2, secret: self.key.secret))
        XCTAssertEqual(other.decode(packetText, postId: 1), .unreadable)
        XCTAssertEqual(other.decodeFile(Data(base64Encoded: packetFile)!, postId: 1), .unreadable)
        XCTAssertEqual(codec.decode("hello", postId: 1), .foreign)
        XCTAssertEqual(codec.decode("YORU1:a:1:0:AA", postId: 1), .unreadable)
    }

    func testMediaCipher() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(yoruSyncRandomId())
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path: (String) -> String = { folder.appendingPathComponent($0).path }
        let salt = Data(repeating: 9, count: 32)
        for (name, size) in [("small", 10), ("empty", 0), ("exact", 1 << 20), ("big", (2 << 20) + 5)] {
            let data = name == "small" ? Data("0123456789".utf8) : Data((0 ..< size).map { UInt8(truncatingIfNeeded: $0 * 7 + $0 / 251) })
            try data.write(to: URL(fileURLWithPath: path(name)))
            XCTAssertTrue(YoruSyncMediaCipher.encrypt(source: path(name), target: path(name + ".enc"), key: self.key, salt: salt))
            XCTAssertTrue(YoruSyncMediaCipher.decrypt(source: path(name + ".enc"), target: path(name + ".dec"), key: self.key))
            XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path(name + ".dec"))), data)
            var encrypted = try Data(contentsOf: URL(fileURLWithPath: path(name + ".enc")))
            if name == "small" || name == "empty" {
                XCTAssertEqual(encrypted.map { String(format: "%02x", $0) }.joined(), name == "small" ? smallFile : emptyFile)
            }
            encrypted.removeLast(name == "big" ? 21 : 1)
            try encrypted.write(to: URL(fileURLWithPath: path(name + ".enc")))
            XCTAssertFalse(YoruSyncMediaCipher.decrypt(source: path(name + ".enc"), target: path(name + ".dec"), key: self.key))
        }
        try FileManager.default.removeItem(at: folder)
    }

    func testLongPacket() {
        let codec = YoruSyncCodec(key: self.key)
        let packet = YoruSyncPacket(dev: "a", name: "a", os: "test", time: 1, cur: 0, ev: [deleted(1, text: String(repeating: "\u{436}", count: 9000))])
        let texts = codec.encode(packet)
        XCTAssertGreaterThan(texts.count, 5)
        XCTAssertTrue(texts.allSatisfy { $0.utf16.count <= 4096 })
        for (index, text) in texts.enumerated().reversed() {
            let result = codec.decode(text, postId: Int32(index + 1))
            XCTAssertEqual(result, index == 0 ? .packet(packet, postIds: (1 ... Int32(texts.count)).map { $0 }) : .partial)
        }
    }

    func testBothSawTheDeletion() {
        let channel = Channel()
        let clients = [Client("a", key: self.key), Client("b", key: self.key)]
        var now = self.hello(clients, channel, now: 1000)
        for client in clients {
            client.files.insert("u42:1")
            client.state.enqueue(deleted(1, media: true), now: now)
        }
        now = self.run(clients, channel, from: now, seconds: 90)
        XCTAssertEqual(clients.map { $0.applied.count }, [0, 1])
        XCTAssertEqual(clients.map { $0.uploadCount }, [0, 0])
        XCTAssertLessThanOrEqual(channel.posts.count, 2)
        XCTAssertFalse(clients[0].state.hasOutgoing || clients[1].state.hasOutgoing)
        XCTAssertEqual(clients[0].state.devices.keys.sorted(), ["b"])
    }

    func testMissingMediaIsRequested() {
        let channel = Channel()
        let clients = [Client("a", key: self.key), Client("b", key: self.key)]
        var now = self.hello(clients, channel, now: 1000)
        clients[1].files.insert("u42:1")
        clients[1].state.enqueue(deleted(1, media: true), now: now)
        now = self.run(clients, channel, from: now, seconds: 90)
        XCTAssertEqual(clients[0].applied.count, 1)
        XCTAssertTrue(clients[0].files.contains("u42:1"))
        XCTAssertEqual(clients[1].uploadCount, 1)
        XCTAssertLessThanOrEqual(channel.posts.count, 2)
    }

    func testOfflineDevice() {
        let channel = Channel()
        let clients = [Client("a", key: self.key), Client("b", key: self.key)]
        var now = self.hello(clients, channel, now: 1000)
        for id in 1 ... 60 as ClosedRange<Int32> {
            clients[0].files.insert("u42:\(id)")
            clients[0].state.enqueue(deleted(id, media: id % 20 == 0), now: now)
        }
        now = self.run([clients[0]], channel, from: now, seconds: 90)
        XCTAssertEqual(clients[0].uploadCount, 3)
        XCTAssertGreaterThan(channel.posts.count, 4)
        now = self.run([clients[1]], channel, from: now + 5000, seconds: 30)
        XCTAssertEqual(clients[1].applied.count, 60)
        XCTAssertEqual(clients[1].files.count, 3)
        now = self.run(clients, channel, from: now, seconds: 60)
        XCTAssertLessThanOrEqual(channel.posts.count, 2)
        XCTAssertEqual(clients[0].uploadCount, 3)
        XCTAssertEqual(clients[0].applied.count, 0)
    }

    func testThreeDevices() {
        let channel = Channel()
        let clients = ["a", "b", "c"].map { Client($0, key: self.key) }
        var now = self.hello(clients, channel, now: 1000)
        clients[1].files.insert("u42:1")
        clients[1].state.enqueue(deleted(1, media: true), now: now)
        now = self.run([clients[0], clients[1]], channel, from: now, seconds: 120)
        XCTAssertEqual(clients[0].applied.count, 1)
        XCTAssertTrue(channel.posts.count > 3)
        now = self.run(clients, channel, from: now, seconds: 120)
        XCTAssertEqual(clients[2].applied.count, 1)
        XCTAssertTrue(clients[2].files.contains("u42:1"))
        XCTAssertLessThanOrEqual(channel.posts.count, 4)
        XCTAssertEqual(clients[1].uploadCount, 1)
    }

    func testForeignAndBrokenPosts() {
        let channel = Channel()
        let clients = [Client("a", key: self.key), Client("b", key: self.key)]
        channel.post("my note")
        channel.post("YORU1:zzzz:1:1:AAAA")
        var now = self.hello(clients, channel, now: 1000)
        clients[0].state.enqueue(deleted(1), now: now)
        now = self.run(clients, channel, from: now, seconds: 60)
        XCTAssertEqual(clients[1].applied.count, 1)
        XCTAssertTrue(channel.posts.count > 4)
        now = self.run(clients, channel, from: now + 3 * 86400, seconds: 10)
        clients[0].state.enqueue(deleted(2), now: now)
        now = self.run(clients, channel, from: now, seconds: 60)
        XCTAssertEqual(channel.posts.values.filter { $0.hasPrefix("YORU1:") || $0.hasPrefix("file:") }.count, 3)
        XCTAssertTrue(channel.posts.values.contains("my note"))
    }

    func testLeaving() {
        let channel = Channel()
        let clients = [Client("a", key: self.key), Client("b", key: self.key)]
        var now = self.hello(clients, channel, now: 1000)
        let bye = YoruSyncPacket(dev: "b", name: "b", os: "test", time: Int32(now), cur: 0, ev: [YoruSyncEvent(kind: .bye)])
        channel.post(file: clients[1].codec.encodeFile(bye)!.data)
        now = self.run([clients[0]], channel, from: now, seconds: 3)
        XCTAssertTrue(clients[0].state.devices.isEmpty)
    }
}
