import Foundation
import Postbox
import YoruSettings

public final class YoruReadDates: @unchecked Sendable {
    public static let shared = YoruReadDates()

    private struct Mark: Codable {
        let maxId: Int32
        let date: Int32
    }

    private static let maxMarksPerPeer = 500

    private let queue = DispatchQueue(label: "org.yoru.readDates")
    private let fileURL: URL?
    private var marks: [Int64: [Mark]] = [:]
    private var isLoaded = false
    private var isSaveScheduled = false

    private init() {
        if let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            self.fileURL = directory.appendingPathComponent("yoru-read-dates.json")
        } else {
            self.fileURL = nil
        }
    }

    private func loadIfNeeded() {
        if self.isLoaded {
            return
        }
        self.isLoaded = true
        guard let fileURL = self.fileURL, let data = try? Data(contentsOf: fileURL), let decoded = try? JSONDecoder().decode([String: [Mark]].self, from: data) else {
            return
        }
        for (key, value) in decoded {
            if let peerId = Int64(key) {
                self.marks[peerId] = value
            }
        }
    }

    private func scheduleSave() {
        if self.isSaveScheduled {
            return
        }
        self.isSaveScheduled = true
        self.queue.asyncAfter(deadline: .now() + 2.0) {
            self.isSaveScheduled = false
            guard let fileURL = self.fileURL else {
                return
            }
            var encoded: [String: [Mark]] = [:]
            for (peerId, value) in self.marks {
                encoded[String(peerId)] = value
            }
            if let data = try? JSONEncoder().encode(encoded) {
                try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

    func recordOutgoingRead(peerId: PeerId, maxId: Int32, date: Int32) {
        if !YoruSaveSettings.shared.saveReadDate {
            return
        }
        self.queue.async {
            self.loadIfNeeded()
            var peerMarks = self.marks[peerId.toInt64()] ?? []
            if let last = peerMarks.last, last.maxId >= maxId {
                return
            }
            peerMarks.append(Mark(maxId: maxId, date: date))
            if peerMarks.count > YoruReadDates.maxMarksPerPeer {
                peerMarks.removeFirst(peerMarks.count - YoruReadDates.maxMarksPerPeer)
            }
            self.marks[peerId.toInt64()] = peerMarks
            self.scheduleSave()
        }
    }

    public func readDate(messageId: MessageId) -> Int32? {
        return self.queue.sync {
            self.loadIfNeeded()
            guard let peerMarks = self.marks[messageId.peerId.toInt64()] else {
                return nil
            }
            return peerMarks.first(where: { $0.maxId >= messageId.id })?.date
        }
    }
}
