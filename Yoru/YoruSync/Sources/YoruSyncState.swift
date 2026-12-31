import Foundation

private let yoruSyncDay: Double = 24.0 * 60.0 * 60.0
private let yoruSyncExpiration: Double = 30.0 * yoruSyncDay
private let yoruSyncStuckExpiration: Double = 2.0 * yoruSyncDay
private let yoruSyncUploadDelay: Double = 20.0
private let yoruSyncAckDelay: Double = 5.0
private let yoruSyncMaxEvents = 40
private let yoruSyncMaxPacketSize = 40 * 1024
private let yoruSyncMaxSeen = 20000

public struct YoruSyncState: Codable {
    public struct Device: Codable, Equatable {
        public var name: String
        public var os: String
        public var time: Int32
        var cursor: Int32
        var lastPost: Int32
    }

    struct Post: Codable, Equatable {
        var dev: String?
        var time: Int32
        var isProcessed: Bool
    }

    struct Outgoing: Codable, Equatable {
        var event: YoruSyncEvent
        var notBefore: Double
    }

    struct Upload: Codable, Equatable {
        var post: Int32
        var date: Double
        var deadline: Double
        var isNeeded: Bool
        var attempts: Int
    }

    public let dev: String
    public private(set) var devices: [String: Device] = [:]
    var posts: [String: Post] = [:]
    var highest: Int32 = 0
    var outbox: [Outgoing] = []
    var uploads: [String: Upload] = [:]
    var seen: [String: Double] = [:]
    var ackSince: Double?
    var arrivedMedia: [String: Double] = [:]

    public init(dev: String) {
        self.dev = dev
    }

    public var cursor: Int32 {
        var result = self.highest
        for (id, post) in self.posts where !post.isProcessed {
            if let id = Int32(id) {
                result = min(result, id - 1)
            }
        }
        return result
    }

    public var hasOutgoing: Bool {
        return !self.outbox.isEmpty || !self.uploads.isEmpty
    }

    public var waitingCount: Int {
        return self.outbox.count
    }

    public mutating func announce(now: Double) {
        self.ackSince = now - yoruSyncAckDelay
    }

    public func isProcessed(_ postId: Int32) -> Bool {
        return self.posts["\(postId)"]?.isProcessed ?? false
    }

    private func activeDevices(now: Double) -> [String: Device] {
        return self.devices.filter { Double($0.value.time) > now - yoruSyncExpiration }
    }

    private mutating func register(_ postId: Int32, dev: String?, time: Int32, isProcessed: Bool) {
        self.posts["\(postId)"] = Post(dev: dev, time: time, isProcessed: isProcessed)
        self.highest = max(self.highest, postId)
    }

    public mutating func passed(_ postId: Int32) {
        self.highest = max(self.highest, postId)
    }

    public mutating func waiting(_ postId: Int32, time: Int32) {
        self.register(postId, dev: nil, time: time, isProcessed: false)
    }

    public mutating func finish(_ postIds: [Int32]) {
        for postId in postIds {
            self.posts["\(postId)"]?.isProcessed = true
        }
    }

    public mutating func enqueue(_ event: YoruSyncEvent, now: Double) {
        var delay = 0.0
        if let key = event.dedupeKey {
            if self.seen[key] != nil || self.outbox.contains(where: { $0.event.dedupeKey == key }) {
                return
            }
            let order = (Array(self.activeDevices(now: now).keys) + [self.dev]).sorted()
            delay = 3.0 + 5.0 * Double(order.firstIndex(of: self.dev) ?? 0)
        } else if self.outbox.contains(where: { $0.event == event }) {
            return
        }
        self.outbox.append(Outgoing(event: event, notBefore: now + delay))
    }

    public mutating func request(_ key: String, from dev: String, now: Double) {
        if self.arrivedMedia[key] != nil {
            return
        }
        var event = YoruSyncEvent(kind: .need)
        event.k = key
        event.to = dev
        self.enqueue(event, now: now)
    }

    public mutating func receive(_ packet: YoruSyncPacket, postIds: [Int32], now: Double) -> [YoruSyncEvent] {
        let isMine = packet.dev == self.dev
        let lastPost = postIds.max() ?? 0
        for postId in postIds {
            self.register(postId, dev: packet.dev, time: packet.time, isProcessed: isMine)
        }
        if isMine {
            for event in packet.ev where event.media?.has == true && event.kind == .deleted {
                if let key = event.messageKey {
                    self.uploads[key] = Upload(post: lastPost, date: now, deadline: now + yoruSyncUploadDelay, isNeeded: self.uploads[key]?.isNeeded ?? false, attempts: 0)
                }
            }
            return []
        }
        if packet.ev.contains(where: { $0.kind == .bye }) {
            self.devices[packet.dev] = nil
            self.finish(postIds)
            return []
        }
        if (self.devices[packet.dev]?.lastPost ?? 0) <= lastPost {
            self.devices[packet.dev] = Device(name: packet.name, os: packet.os, time: packet.time, cursor: packet.cur, lastPost: lastPost)
        }
        var result: [YoruSyncEvent] = []
        for event in packet.ev {
            if event.kind == .need {
                if event.to == self.dev, let key = event.k {
                    var upload = self.uploads[key] ?? Upload(post: 0, date: now, deadline: now, isNeeded: true, attempts: 0)
                    upload.isNeeded = true
                    self.uploads[key] = upload
                }
            } else if let key = event.dedupeKey {
                self.outbox.removeAll(where: { $0.event.dedupeKey == key })
                if self.seen[key] == nil {
                    self.markSeen(key, now: now)
                    result.append(event)
                }
            }
        }
        let others = self.activeDevices(now: now)
        self.uploads = self.uploads.filter { _, upload in
            return upload.isNeeded || others.isEmpty || upload.post == 0 || others.values.contains(where: { $0.cursor < upload.post })
        }
        if !packet.ev.isEmpty && self.ackSince == nil {
            self.ackSince = now
        }
        return result
    }

    public mutating func receive(_ header: YoruSyncMediaHeader, postId: Int32, time: Int32, now: Double) -> Bool {
        let isMine = header.dev == self.dev
        self.register(postId, dev: header.dev, time: time, isProcessed: isMine)
        self.uploads[header.k] = nil
        self.arrivedMedia[header.k] = now
        self.outbox.removeAll(where: { $0.event.kind == .need && $0.event.k == header.k })
        if !isMine && self.ackSince == nil {
            self.ackSince = now
        }
        return !isMine
    }

    private mutating func markSeen(_ key: String, now: Double) {
        self.seen[key] = now
        if self.seen.count > yoruSyncMaxSeen {
            for (key, _) in self.seen.sorted(by: { $0.value < $1.value }).prefix(yoruSyncMaxSeen / 4) {
                self.seen[key] = nil
            }
        }
    }

    public mutating func nextPacket(name: String, os: String, now: Double) -> YoruSyncPacket? {
        var ready: [YoruSyncEvent] = []
        var size = 0
        let candidates = self.outbox.filter { $0.notBefore <= now }.sorted(by: { ($0.event.dedupeKey == nil ? 0 : 1, $0.notBefore) < ($1.event.dedupeKey == nil ? 0 : 1, $1.notBefore) })
        for item in candidates.prefix(yoruSyncMaxEvents) {
            size += (try? JSONEncoder().encode(item.event))?.count ?? 0
            if size > yoruSyncMaxPacketSize && !ready.isEmpty {
                break
            }
            ready.append(item.event)
        }
        if ready.isEmpty {
            guard let ackSince = self.ackSince, now >= ackSince + yoruSyncAckDelay else {
                return nil
            }
        }
        self.ackSince = nil
        return YoruSyncPacket(dev: self.dev, name: name, os: os, time: Int32(now), cur: self.cursor, ev: ready)
    }

    public mutating func sent(_ packet: YoruSyncPacket, now: Double) {
        self.outbox.removeAll(where: { packet.ev.contains($0.event) })
        for event in packet.ev {
            if let key = event.dedupeKey {
                self.markSeen(key, now: now)
            }
        }
    }

    public mutating func failed(_ packet: YoruSyncPacket, now: Double) {
        self.ackSince = now + 25.0
        for i in 0 ..< self.outbox.count where packet.ev.contains(self.outbox[i].event) {
            self.outbox[i].notBefore = now + 30.0
        }
    }

    public func readyUploads(now: Double) -> [String] {
        let hasOthers = !self.activeDevices(now: now).isEmpty
        return self.uploads.filter { hasOthers && $0.value.deadline <= now || $0.value.isNeeded && $0.value.attempts == 0 }.sorted(by: { $0.value.date < $1.value.date }).map { $0.key }
    }

    public mutating func uploaded(_ key: String) {
        self.uploads[key] = nil
    }

    public mutating func uploadFailed(_ key: String, now: Double) {
        guard var upload = self.uploads[key] else {
            return
        }
        upload.attempts += 1
        upload.deadline = now + 60.0 * Double(upload.attempts)
        self.uploads[key] = upload.attempts >= 6 ? nil : upload
    }

    public func removablePosts(now: Double) -> [Int32] {
        let others = self.activeDevices(now: now)
        var latest: [String: Int32] = [:]
        for (id, post) in self.posts {
            if let id = Int32(id), let dev = post.dev, dev == self.dev || others[dev] != nil {
                latest[dev] = max(latest[dev] ?? 0, id)
            }
        }
        let cursor = self.cursor
        return self.posts.compactMap { id, post -> Int32? in
            guard let id = Int32(id), let dev = post.dev, latest[dev] != id else {
                return nil
            }
            if Double(post.time) < now - yoruSyncExpiration {
                return id
            }
            if others.isEmpty || id > cursor || others.contains(where: { $0.key != dev && $0.value.cursor < id }) {
                return nil
            }
            return id
        }.sorted()
    }

    public mutating func removed(_ postIds: [Int32]) {
        for postId in postIds {
            self.posts["\(postId)"] = nil
        }
    }

    public mutating func expire(now: Double) {
        for (id, post) in self.posts where !post.isProcessed && Double(post.time) < now - (post.dev == nil ? yoruSyncStuckExpiration : yoruSyncExpiration) {
            self.posts[id]?.isProcessed = true
        }
        self.uploads = self.uploads.filter { $0.value.date > now - yoruSyncExpiration }
        self.arrivedMedia = self.arrivedMedia.filter { $0.value > now - yoruSyncExpiration }
    }
}
