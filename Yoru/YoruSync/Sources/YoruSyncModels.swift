import Foundation

public struct YoruSyncEntity: Codable, Equatable {
    public var t: String
    public var o: Int
    public var l: Int
    public var u: String?
    public var id: String?

    public init(t: String, o: Int, l: Int, u: String? = nil, id: String? = nil) {
        self.t = t
        self.o = o
        self.l = l
        self.u = u
        self.id = id
    }
}

public struct YoruSyncVersion: Codable, Equatable {
    public var date: Int32
    public var text: String
    public var ent: [YoruSyncEntity]?

    public init(date: Int32, text: String, ent: [YoruSyncEntity]?) {
        self.date = date
        self.text = text
        self.ent = ent
    }
}

public struct YoruSyncMedia: Codable, Equatable {
    public enum Kind: String {
        case photo
        case video
        case round
        case voice
        case audio
        case gif
        case sticker
        case file
    }

    public var kind: String
    public var size: Int64
    public var mime: String?
    public var name: String?
    public var w: Int32?
    public var h: Int32?
    public var dur: Double?
    public var wave: String?
    public var title: String?
    public var perf: String?
    public var alt: String?
    public var thumb: String?
    public var has: Bool?

    public init(kind: Kind, size: Int64) {
        self.kind = kind.rawValue
        self.size = size
    }
}

public struct YoruSyncEvent: Codable, Equatable {
    public enum Kind: String {
        case deleted = "del"
        case edited = "edit"
        case need
        case bye
    }

    public var t: String
    public var chat: String?
    public var id: Int32?
    public var date: Int32?
    public var del: Int32?
    public var from: String?
    public var name: String?
    public var out: Bool?
    public var text: String?
    public var ent: [YoruSyncEntity]?
    public var reply: Int32?
    public var fwd: String?
    public var group: String?
    public var topic: String?
    public var media: YoruSyncMedia?
    public var edits: [YoruSyncVersion]?
    public var k: String?
    public var to: String?

    public init(kind: Kind, chat: String? = nil, id: Int32? = nil) {
        self.t = kind.rawValue
        self.chat = chat
        self.id = id
    }

    public var kind: Kind? {
        return Kind(rawValue: self.t)
    }

    public var messageKey: String? {
        guard let chat = self.chat, let id = self.id else {
            return nil
        }
        return "\(chat):\(id)"
    }

    var dedupeKey: String? {
        guard let messageKey = self.messageKey else {
            return nil
        }
        switch self.kind {
        case .deleted:
            return "del:\(messageKey)"
        case .edited:
            return "edit:\(messageKey):\((self.edits ?? []).map { "\($0.date)" }.joined(separator: ","))"
        default:
            return nil
        }
    }
}

public struct YoruSyncPacket: Codable, Equatable {
    public var v: Int
    public var dev: String
    public var name: String
    public var os: String
    public var time: Int32
    public var cur: Int32
    public var ev: [YoruSyncEvent]

    public init(dev: String, name: String, os: String, time: Int32, cur: Int32, ev: [YoruSyncEvent]) {
        self.v = 1
        self.dev = dev
        self.name = name
        self.os = os
        self.time = time
        self.cur = cur
        self.ev = ev
    }
}

public struct YoruSyncMediaHeader: Codable, Equatable {
    public var v: Int
    public var dev: String
    public var k: String
    public var size: Int64

    public init(dev: String, k: String, size: Int64) {
        self.v = 1
        self.dev = dev
        self.k = k
        self.size = size
    }
}
