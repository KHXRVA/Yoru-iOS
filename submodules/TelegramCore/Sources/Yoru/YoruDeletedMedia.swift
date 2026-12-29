import Foundation
import Postbox
import SwiftSignalKit
import YoruSettings

private let yoruMaxFetchedSize: Int64 = 50 * 1024 * 1024
private let yoruMegabyte: Int64 = 1024 * 1024

private func yoruMediaKind(_ media: Media) -> YoruMediaKind? {
    if media is TelegramMediaImage {
        return .photo
    }
    guard let file = media as? TelegramMediaFile else {
        return nil
    }
    if file.isInstantVideo {
        return .round
    } else if file.isVoice {
        return .voice
    } else if file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
        return .sticker
    } else if file.isAnimated {
        return .gif
    } else if file.isVideo {
        return .video
    }
    return .file
}

public final class YoruDeletedMedia: @unchecked Sendable {
    private struct Entry: Codable {
        let date: Int32
        let size: Int64
    }

    private static let instances = Atomic<[String: YoruDeletedMedia]>(value: [:])

    public static func shared(mediaBox: MediaBox) -> YoruDeletedMedia {
        return self.instances.modify { instances in
            var instances = instances
            if instances[mediaBox.basePath] == nil {
                instances[mediaBox.basePath] = YoruDeletedMedia(mediaBox: mediaBox)
            }
            return instances
        }[mediaBox.basePath]!
    }

    private let queue = Queue(name: "YoruDeletedMedia", qos: .utility)
    private let mediaBox: MediaBox
    private let folder: String
    private let indexPath: String
    private var entries: [String: Entry] = [:]
    private var isLoaded = false
    private let fetches = DisposableSet()

    private init(mediaBox: MediaBox) {
        self.mediaBox = mediaBox
        self.folder = (mediaBox.basePath as NSString).deletingLastPathComponent + "/yoru-deleted-media"
        self.indexPath = self.folder + "/index.json"
    }

    public func start() {
        self.queue.async {
            self.loadIfNeeded()
            self.restoreMissing()
            self.applyLimits()
        }
    }

    public func restore() {
        self.queue.async {
            self.loadIfNeeded()
            self.restoreMissing()
        }
    }

    public func applySettings() {
        self.queue.async {
            self.loadIfNeeded()
            self.applyLimits()
        }
    }

    public func usage() -> Signal<(count: Int, size: Int64), NoError> {
        return Signal { subscriber in
            self.queue.async {
                self.loadIfNeeded()
                subscriber.putNext((self.entries.count, self.entries.values.reduce(0, { $0 + $1.size })))
                subscriber.putCompletion()
            }
            return EmptyDisposable
        }
    }

    public func removeAll() {
        self.queue.async {
            self.loadIfNeeded()
            for name in self.entries.keys {
                self.removeFile(name)
            }
            self.entries.removeAll()
            self.save()
        }
    }

    func remove(message: Message) {
        let resources = self.resources(message: message).map { $0.resource }
        self.queue.async {
            self.loadIfNeeded()
            for resource in resources {
                let name = self.name(resource)
                if self.entries.removeValue(forKey: name) != nil {
                    self.removeFile(name)
                }
            }
            self.save()
        }
    }

    func keep(message: Message) {
        let resources = self.resources(message: message)
        if resources.isEmpty {
            return
        }
        let messageReference = MessageReference(message)
        let peerId = message.id.peerId
        self.queue.async {
            self.loadIfNeeded()
            for (media, resource) in resources {
                if self.link(resource) {
                    continue
                }
                if let size = resource.size, size > yoruMaxFetchedSize {
                    continue
                }
                let contentType: MediaResourceUserContentType
                if let file = media as? TelegramMediaFile {
                    contentType = MediaResourceUserContentType(file: file)
                } else {
                    contentType = .image
                }
                let reference = MediaResourceReference.media(media: .message(message: messageReference, media: media), resource: resource)
                self.fetches.add((fetchedMediaResource(mediaBox: self.mediaBox, userLocation: .peer(peerId), userContentType: contentType, reference: reference)
                |> deliverOn(self.queue)).start(completed: { [weak self] in
                    guard let self else {
                        return
                    }
                    let _ = self.link(resource)
                    self.applyLimits()
                }))
            }
            self.applyLimits()
        }
    }

    private func resources(message: Message) -> [(media: Media, resource: MediaResource)] {
        var result: [(media: Media, resource: MediaResource)] = []
        for media in message.effectiveMedia {
            guard let kind = yoruMediaKind(media), YoruDeletedSettings.shared.saves(kind) else {
                continue
            }
            if let image = media as? TelegramMediaImage {
                if let representation = largestImageRepresentation(image.representations) {
                    result.append((image, representation.resource))
                }
            } else if let file = media as? TelegramMediaFile {
                result.append((file, file.resource))
                if let representation = largestImageRepresentation(file.previewRepresentations) {
                    result.append((file, representation.resource))
                }
            }
        }
        return result
    }

    private func name(_ resource: MediaResource) -> String {
        return (self.mediaBox.storePathsForId(resource.id).complete as NSString).lastPathComponent
    }

    private func link(_ resource: MediaResource) -> Bool {
        let name = self.name(resource)
        if self.entries[name] != nil {
            return true
        }
        guard let path = self.mediaBox.completedResourcePath(resource) else {
            return false
        }
        let target = self.folder + "/" + name
        let manager = FileManager.default
        try? manager.createDirectory(atPath: self.folder, withIntermediateDirectories: true)
        if !manager.fileExists(atPath: target) {
            if (try? manager.linkItem(atPath: path, toPath: target)) == nil, (try? manager.copyItem(atPath: path, toPath: target)) == nil {
                return false
            }
        }
        let size = ((try? manager.attributesOfItem(atPath: target))?[.size] as? NSNumber)?.int64Value ?? 0
        self.entries[name] = Entry(date: Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970), size: size)
        self.save()
        return true
    }

    private func restoreMissing() {
        let manager = FileManager.default
        for name in self.entries.keys {
            let source = self.folder + "/" + name
            let target = self.mediaBox.basePath + "/" + name
            if manager.fileExists(atPath: source), !manager.fileExists(atPath: target) {
                try? manager.linkItem(atPath: source, toPath: target)
            }
        }
    }

    private func applyLimits() {
        let settings = YoruDeletedSettings.shared
        let limit = Int64(settings.limitMegabytes) * yoruMegabyte
        let days = settings.keepDays
        if limit <= 0 && days <= 0 {
            return
        }
        let now = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
        var removed: [String] = []
        var total: Int64 = 0
        var kept: [(name: String, entry: Entry)] = []
        for (name, entry) in self.entries {
            if days > 0 && entry.date < now - Int32(days) * 24 * 60 * 60 {
                removed.append(name)
            } else {
                total += entry.size
                kept.append((name, entry))
            }
        }
        if limit > 0 && total > limit {
            let target = limit / 10 * 9
            for (name, entry) in kept.sorted(by: { $0.entry.date < $1.entry.date }) {
                if total <= target {
                    break
                }
                total -= entry.size
                removed.append(name)
            }
        }
        if removed.isEmpty {
            return
        }
        for name in removed {
            self.entries.removeValue(forKey: name)
            self.removeFile(name)
        }
        self.save()
    }

    private func removeFile(_ name: String) {
        try? FileManager.default.removeItem(atPath: self.folder + "/" + name)
    }

    private func loadIfNeeded() {
        if self.isLoaded {
            return
        }
        self.isLoaded = true
        if let data = try? Data(contentsOf: URL(fileURLWithPath: self.indexPath)), let entries = try? JSONDecoder().decode([String: Entry].self, from: data) {
            self.entries = entries
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(self.entries) else {
            return
        }
        try? FileManager.default.createDirectory(atPath: self.folder, withIntermediateDirectories: true)
        try? data.write(to: URL(fileURLWithPath: self.indexPath), options: .atomic)
    }
}
