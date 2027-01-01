import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi
import MtProtoKit
import YoruSettings
import YoruSync

private let yoruSyncPollInterval: Double = 60.0
private let yoruSyncPacketDelay: Int32 = 12
private let yoruSyncMediaDelay: Int32 = 30
private let yoruSyncMaxFileSize: Int64 = 2_000_000_000

private func yoruSyncNow() -> Double {
    return CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970
}

public struct YoruSyncStatus: Equatable {
    public enum Problem: Equatable {
        case channelUnavailable
        case unreadable
    }

    public struct Device: Equatable {
        public let name: String
        public let time: Int32
        public let isCurrent: Bool
    }

    public var isOn = false
    public var keyText: String?
    public var channelId: PeerId?
    public var megabytes: Int = 0
    public var devices: [Device] = []
    public var waitingCount = 0
    public var receivedCount = 0
    public var lastSync: Int32?
    public var problem: Problem?
}

public final class YoruSyncEngine {
    private struct Config: Codable {
        var isOn: Bool
        var key: String
        var megabytes: Int
        var receivedCount: Int
        var lastSync: Int32?
    }

    private struct Download {
        let postId: Int32
        let key: String
        let file: TelegramMediaFile
        let date: Int32
    }

    public static var deviceName = "iPhone"

    private static let engines = Atomic<[PeerId: YoruSyncEngine]>(value: [:])
    private static let channels = Atomic<[PeerId: PeerId]>(value: [:])
    private static let hiddenChannels = Atomic<[PeerId: PeerId]>(value: [:])

    static func start(account: Account) {
        let engine = YoruSyncEngine(account: account)
        let _ = self.engines.modify { engines in
            var engines = engines
            engines[account.peerId] = engine
            return engines
        }
        engine.queue.async {
            engine.load()
        }
    }

    public static func current(accountPeerId: PeerId) -> YoruSyncEngine? {
        return self.engines.with { $0[accountPeerId] }
    }

    public static func isChannel(_ peerId: PeerId) -> Bool {
        if peerId.namespace != Namespaces.Peer.CloudChannel {
            return false
        }
        return self.channels.with { $0.values.contains(peerId) }
    }

    static func hiddenChannel(accountPeerId: PeerId) -> PeerId? {
        return self.hiddenChannels.with { $0[accountPeerId] }
    }

    static func deleted(accountPeerId: PeerId, message: Message, date: Int32) {
        guard let engine = self.current(accountPeerId: accountPeerId), self.channels.with({ $0[accountPeerId] != nil }) else {
            return
        }
        engine.queue.async {
            engine.enqueueDeleted(message: message, date: date)
        }
    }

    static func edited(accountPeerId: PeerId, messageId: MessageId, entry: YoruEditHistoryMessageAttribute.Entry) {
        guard let engine = self.current(accountPeerId: accountPeerId), self.channels.with({ $0[accountPeerId] != nil }), let event = yoruSyncEditedEvent(messageId: messageId, entries: [entry]) else {
            return
        }
        engine.queue.async {
            engine.enqueue(event)
        }
    }

    static func received(accountPeerId: PeerId, messages: [StoreMessage]) {
        guard let channelId = self.channels.with({ $0[accountPeerId] }), messages.contains(where: { message in
            if case let .Id(id) = message.id {
                return id.peerId == channelId
            }
            return false
        }), let engine = self.current(accountPeerId: accountPeerId) else {
            return
        }
        engine.queue.async {
            engine.requestPoll()
        }
    }

    private let queue = Queue(name: "YoruSync", qos: .utility)
    private weak var account: Account?
    private let accountPeerId: PeerId
    private let postbox: Postbox
    private let network: Network
    private let configPath: String
    private let statePath: String

    private var config: Config?
    private var key: YoruSyncKey?
    private var codec: YoruSyncCodec?
    private var state: YoruSyncState?
    private var inputPeer: (peer: Api.InputPeer, channel: Api.InputChannel)?
    private var problem: YoruSyncStatus.Problem?
    private var generation = 0

    private var timer: SwiftSignalKit.Timer?
    private var lastPoll: Double = 0.0
    private var lastRemoval: Double = 0.0
    private var needsPoll = false
    private var isPolling = false
    private var isSending = false
    private var isUploading = false
    private var downloads: [Download] = []
    private var packets: [Int32: Data] = [:]
    private var isDownloading = false
    private let disposables = DisposableSet()

    private let statusValue = Atomic<YoruSyncStatus>(value: YoruSyncStatus())

    public static let didChangeNotification = Notification.Name("YoruSyncDidChange")

    public var status: YoruSyncStatus {
        return self.statusValue.with { $0 }
    }

    private init(account: Account) {
        self.account = account
        self.accountPeerId = account.peerId
        self.postbox = account.postbox
        self.network = account.network
        let folder = (account.postbox.mediaBox.basePath as NSString).deletingLastPathComponent
        self.configPath = folder + "/yoru-sync.json"
        self.statePath = folder + "/yoru-sync-state.json"
    }

    deinit {
        self.timer?.invalidate()
        self.disposables.dispose()
    }

    private func load() {
        if let data = try? Data(contentsOf: URL(fileURLWithPath: self.configPath)), let config = try? JSONDecoder().decode(Config.self, from: data) {
            self.config = config
            self.key = YoruSyncKey(text: config.key)
        }
        if let data = try? Data(contentsOf: URL(fileURLWithPath: self.statePath)) {
            self.state = try? JSONDecoder().decode(YoruSyncState.self, from: data)
        }
        self.restart()
    }

    private func saveConfig() {
        if let config = self.config, let data = try? JSONEncoder().encode(config) {
            try? data.write(to: URL(fileURLWithPath: self.configPath), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } else {
            try? FileManager.default.removeItem(atPath: self.configPath)
        }
    }

    private func saveState() {
        if let state = self.state, let data = try? JSONEncoder().encode(state) {
            try? data.write(to: URL(fileURLWithPath: self.statePath), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } else {
            try? FileManager.default.removeItem(atPath: self.statePath)
        }
    }

    private func updateStatus() {
        var status = YoruSyncStatus()
        if let config = self.config, let key = self.key {
            status.isOn = config.isOn
            status.keyText = config.key
            status.channelId = PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(key.channelId))
            status.megabytes = config.megabytes
            status.receivedCount = config.receivedCount
            status.lastSync = config.lastSync
            status.problem = config.isOn ? self.problem : nil
        }
        if let state = self.state, status.isOn {
            status.devices = [YoruSyncStatus.Device(name: YoruSyncEngine.deviceName, time: 0, isCurrent: true)] + state.devices.values.sorted(by: { $0.time > $1.time }).map { YoruSyncStatus.Device(name: $0.name, time: $0.time, isCurrent: false) }
            status.waitingCount = state.waitingCount + self.downloads.count
        }
        if self.statusValue.swap(status) != status {
            Queue.mainQueue().async {
                NotificationCenter.default.post(name: YoruSyncEngine.didChangeNotification, object: nil)
            }
        }
    }

    private func restart() {
        self.generation += 1
        self.timer?.invalidate()
        self.timer = nil
        self.inputPeer = nil
        self.problem = nil
        self.isPolling = false
        self.isSending = false
        self.isUploading = false
        self.isDownloading = false
        self.downloads.removeAll()
        self.packets.removeAll()
        let isActive = self.config?.isOn == true && self.key != nil
        let accountPeerId = self.accountPeerId
        let channelId = self.key.flatMap { PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value($0.channelId)) }
        let _ = YoruSyncEngine.channels.modify { channels in
            var channels = channels
            channels[accountPeerId] = isActive ? channelId : nil
            return channels
        }
        let _ = YoruSyncEngine.hiddenChannels.modify { channels in
            var channels = channels
            channels[accountPeerId] = channelId
            return channels
        }
        if isActive, let key = self.key {
            self.codec = YoruSyncCodec(key: key)
            if self.state == nil {
                self.state = YoruSyncState(dev: yoruSyncRandomId())
                self.state?.announce(now: yoruSyncNow())
                self.saveState()
            }
            self.needsPoll = true
            let timer = SwiftSignalKit.Timer(timeout: 1.0, repeat: true, completion: { [weak self] in
                self?.tick()
            }, queue: self.queue)
            self.timer = timer
            timer.start()
        } else {
            self.codec = nil
        }
        self.updateStatus()
    }

    public func connect(keyText: String, megabytes: Int) -> Bool {
        guard let key = YoruSyncKey(text: keyText), key.accountId == self.accountPeerId.id._internalGetInt64Value() else {
            return false
        }
        self.queue.async {
            self.config = Config(isOn: true, key: key.text, megabytes: megabytes, receivedCount: 0, lastSync: nil)
            self.key = key
            self.state = nil
            self.saveConfig()
            self.restart()
        }
        return true
    }

    public func setOn(_ value: Bool) {
        self.queue.async {
            if self.config == nil || self.config?.isOn == value {
                return
            }
            self.config?.isOn = value
            self.saveConfig()
            self.restart()
        }
    }

    public func setMegabytes(_ value: Int) {
        self.queue.async {
            self.config?.megabytes = value
            self.saveConfig()
            self.updateStatus()
        }
    }

    public func syncNow() {
        self.queue.async {
            self.requestPoll()
        }
    }

    public func disconnect() {
        self.queue.async {
            if self.config?.isOn == true, let codec = self.codec, let state = self.state, let inputPeer = self.inputPeer {
                let packet = YoruSyncPacket(dev: state.dev, name: YoruSyncEngine.deviceName, os: "ios", time: Int32(yoruSyncNow()), cur: state.cursor, ev: [YoruSyncEvent(kind: .bye)])
                let _ = self.send(packet: packet, codec: codec, inputPeer: inputPeer.peer).start()
            }
            self.config = nil
            self.key = nil
            self.state = nil
            self.saveConfig()
            self.saveState()
            self.restart()
        }
    }

    private func requestPoll() {
        self.needsPoll = true
        self.tick()
    }

    private var maxFileSize: Int64 {
        guard let megabytes = self.config?.megabytes, megabytes >= 0 else {
            return 0
        }
        return megabytes == 0 ? yoruSyncMaxFileSize : min(yoruSyncMaxFileSize, Int64(megabytes) * 1024 * 1024)
    }

    private func enqueueDeleted(message: Message, date: Int32) {
        if let event = yoruSyncDeletedEvent(message: message, date: date, maxFileSize: self.maxFileSize) {
            self.enqueue(event)
        }
    }

    private func enqueue(_ event: YoruSyncEvent) {
        if self.config?.isOn != true {
            return
        }
        self.state?.enqueue(event, now: yoruSyncNow())
        self.saveState()
        self.needsPoll = true
        self.updateStatus()
    }

    private func tick() {
        guard self.config?.isOn == true, let state = self.state, self.codec != nil, !YoruRemote.shared.isOff(.sync) else {
            return
        }
        if self.account == nil {
            self.timer?.invalidate()
            self.timer = nil
            return
        }
        guard let inputPeer = self.inputPeer else {
            self.resolveChannel()
            return
        }
        let now = yoruSyncNow()
        if !self.isPolling && (self.needsPoll || now - self.lastPoll > yoruSyncPollInterval) {
            self.poll(inputPeer: inputPeer.peer)
        }
        if self.isPolling {
            return
        }
        if !self.isSending {
            self.sendNext(inputPeer: inputPeer.peer, now: now)
        }
        if !self.isUploading, let key = state.readyUploads(now: now).first {
            self.upload(key: key, inputPeer: inputPeer.peer)
        }
        self.downloadNext()
        if now - self.lastRemoval > 10.0 {
            self.lastRemoval = now
            self.state?.expire(now: now)
            self.removePosts(channel: inputPeer.channel, now: now)
        }
    }

    private func perform<T>(_ signal: Signal<T, NoError>, _ f: @escaping (YoruSyncEngine, T) -> Void) {
        let generation = self.generation
        let disposable = MetaDisposable()
        self.disposables.add(disposable)
        disposable.set((signal
        |> take(1)
        |> deliverOn(self.queue)).start(next: { [weak self, weak disposable] value in
            guard let self else {
                return
            }
            if let disposable {
                self.disposables.remove(disposable)
            }
            if self.generation == generation {
                f(self, value)
            }
        }))
    }

    private func resolveChannel() {
        guard let key = self.key, !self.isPolling, yoruSyncNow() - self.lastPoll > (self.problem == nil ? 0.0 : 30.0) else {
            return
        }
        self.isPolling = true
        self.lastPoll = yoruSyncNow()
        let postbox = self.postbox
        let network = self.network
        let accountPeerId = self.accountPeerId
        let peerId = PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(key.channelId))
        let local = postbox.transaction { transaction -> (Api.InputPeer, Api.InputChannel)? in
            return yoruSyncInputPeer(transaction.getPeer(peerId))
        }
        let resolved = local
        |> mapToSignal { result -> Signal<(Api.InputPeer, Api.InputChannel)?, NoError> in
            if let result {
                return .single(result)
            }
            return network.request(Api.functions.channels.getChannels(id: [.inputChannel(.init(channelId: key.channelId, accessHash: key.accessHash))]))
            |> map(Optional.init)
            |> `catch` { _ -> Signal<Api.messages.Chats?, NoError> in
                return .single(nil)
            }
            |> mapToSignal { result -> Signal<(Api.InputPeer, Api.InputChannel)?, NoError> in
                guard let result else {
                    return .single(nil)
                }
                let chats: [Api.Chat]
                switch result {
                case let .chats(data):
                    chats = data.chats
                case let .chatsSlice(data):
                    chats = data.chats
                }
                return postbox.transaction { transaction -> (Api.InputPeer, Api.InputChannel)? in
                    updatePeers(transaction: transaction, accountPeerId: accountPeerId, peers: AccumulatedPeers(transaction: transaction, chats: chats, users: []))
                    return yoruSyncInputPeer(transaction.getPeer(peerId))
                }
            }
        }
        self.perform(resolved, { engine, result in
            engine.isPolling = false
            engine.inputPeer = result.flatMap { (peer: $0.0, channel: $0.1) }
            engine.problem = result == nil ? .channelUnavailable : nil
            engine.updateStatus()
            if result != nil {
                engine.requestPoll()
            }
        })
    }

    private func poll(inputPeer: Api.InputPeer) {
        self.isPolling = true
        self.needsPoll = false
        self.lastPoll = yoruSyncNow()
        self.loadPosts(inputPeer: inputPeer, from: self.state?.cursor ?? 0, needs: [])
    }

    private func loadPosts(inputPeer: Api.InputPeer, from: Int32, needs: [(key: String, dev: String)]) {
        let request = self.network.request(Api.functions.messages.getHistory(peer: inputPeer, offsetId: from + 1, offsetDate: 0, addOffset: -100, limit: 100, maxId: 0, minId: from, hash: 0))
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.messages.Messages?, NoError> in
            return .single(nil)
        }
        self.perform(request, { engine, result in
            guard let result else {
                engine.finishPoll(needs: needs, isSuccess: false)
                return
            }
            let messages: [Api.Message]
            switch result {
            case let .channelMessages(data):
                messages = data.messages
            case let .messages(data):
                messages = data.messages
            case let .messagesSlice(data):
                messages = data.messages
            case .messagesNotModified:
                messages = []
            }
            let posts = messages.compactMap { YoruSyncChannelPost($0) }.filter { $0.id > from }.sorted(by: { $0.id < $1.id })
            engine.process(posts: posts, needs: needs, completion: { engine, needs in
                if let last = posts.last, posts.count >= 50 {
                    engine.loadPosts(inputPeer: inputPeer, from: last.id, needs: needs)
                } else {
                    engine.finishPoll(needs: needs, isSuccess: true)
                }
            })
        })
    }

    private func finishPoll(needs: [(key: String, dev: String)], isSuccess: Bool) {
        self.isPolling = false
        let now = yoruSyncNow()
        for need in needs {
            self.state?.request(need.key, from: need.dev, now: now)
        }
        if isSuccess {
            self.config?.lastSync = Int32(now)
            self.saveConfig()
        } else {
            self.inputPeer = nil
            self.problem = .channelUnavailable
        }
        self.saveState()
        self.updateStatus()
    }

    private func process(posts: [YoruSyncChannelPost], needs: [(key: String, dev: String)], completion: @escaping (YoruSyncEngine, [(key: String, dev: String)]) -> Void) {
        guard let codec = self.codec, let index = posts.firstIndex(where: { self.state?.isProcessed($0.id) != true }) else {
            completion(self, needs)
            return
        }
        let post = posts[index]
        let rest = Array(posts[(index + 1)...])
        if let data = self.packets[post.id] {
            self.process(codec.decodeFile(data, postId: post.id), post: post, rest: rest, needs: needs, completion: completion)
        } else if let file = post.file, YoruSyncCodec.isPacketFile(name: file.fileName, size: file.size) {
            self.perform(self.load(file: file), { engine, data in
                if let data {
                    if engine.packets.count > 100 {
                        engine.packets.removeAll()
                    }
                    engine.packets[post.id] = data
                    engine.process(codec.decodeFile(data, postId: post.id), post: post, rest: rest, needs: needs, completion: completion)
                } else {
                    engine.state?.waiting(post.id, time: post.date)
                    engine.process(posts: rest, needs: needs, completion: completion)
                }
            })
        } else {
            self.process(codec.decode(post.text, postId: post.id), post: post, rest: rest, needs: needs, completion: completion)
        }
    }

    private func load(file: TelegramMediaFile) -> Signal<Data?, NoError> {
        let mediaBox = self.postbox.mediaBox
        let resource = file.resource
        return fetchedMediaResource(mediaBox: mediaBox, userLocation: .other, userContentType: .file, reference: .standalone(resource: resource))
        |> ignoreValues
        |> `catch` { _ -> Signal<Never, NoError> in
            return .complete()
        }
        |> map { _ -> Data? in
        }
        |> then(Signal<Data?, NoError> { subscriber in
            Queue.concurrentBackgroundQueue().async {
                let data = mediaBox.completedResourcePath(resource).flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }
                let _ = mediaBox.removeCachedResources([resource.id], force: true).start()
                subscriber.putNext(data)
                subscriber.putCompletion()
            }
            return EmptyDisposable
        })
        |> timeout(60.0, queue: Queue.concurrentDefaultQueue(), alternate: .single(nil))
    }

    private func process(_ content: YoruSyncPost, post: YoruSyncChannelPost, rest: [YoruSyncChannelPost], needs: [(key: String, dev: String)], completion: @escaping (YoruSyncEngine, [(key: String, dev: String)]) -> Void) {
        let now = yoruSyncNow()
        switch content {
        case .foreign:
            self.state?.passed(post.id)
        case .partial:
            self.state?.waiting(post.id, time: post.date)
        case .unreadable:
            self.state?.waiting(post.id, time: post.date)
            self.problem = .unreadable
        case let .media(header):
            if self.state?.receive(header, postId: post.id, time: post.date, now: now) == true {
                if let file = post.file {
                    if !self.downloads.contains(where: { $0.postId == post.id }) {
                        self.downloads.append(Download(postId: post.id, key: header.k, file: file, date: post.date))
                    }
                } else {
                    self.state?.finish([post.id])
                }
            }
        case let .packet(packet, postIds):
            self.problem = nil
            let events = self.state?.receive(packet, postIds: postIds, now: now) ?? []
            if events.isEmpty {
                self.state?.finish(postIds)
            } else {
                let mediaBox = self.postbox.mediaBox
                let accountPeerId = self.accountPeerId
                let maxFileSize = self.maxFileSize
                let applied = self.postbox.transaction { transaction -> [String] in
                    var missing: [String] = []
                    for event in events {
                        guard let message = yoruSyncApply(transaction: transaction, mediaBox: mediaBox, accountPeerId: accountPeerId, event: event), let media = event.media, media.has == true, media.size <= maxFileSize, let key = event.messageKey, let (_, resource) = yoruSyncMainMedia(message) else {
                            continue
                        }
                        if mediaBox.completedResourcePath(resource) == nil {
                            missing.append(key)
                        }
                    }
                    return missing
                }
                self.perform(applied, { engine, missing in
                    engine.state?.finish(postIds)
                    engine.config?.receivedCount += events.count
                    engine.process(posts: rest, needs: needs + missing.map { (key: $0, dev: packet.dev) }, completion: completion)
                })
                return
            }
        }
        self.process(posts: rest, needs: needs, completion: completion)
    }

    private func sendNext(inputPeer: Api.InputPeer, now: Double) {
        guard let codec = self.codec, let packet = self.state?.nextPacket(name: YoruSyncEngine.deviceName, os: "ios", now: now) else {
            return
        }
        self.isSending = true
        self.saveState()
        self.perform(self.send(packet: packet, codec: codec, inputPeer: inputPeer), { engine, isSuccess in
            engine.isSending = false
            if isSuccess {
                engine.state?.sent(packet, now: yoruSyncNow())
                engine.needsPoll = true
            } else {
                engine.state?.failed(packet, now: yoruSyncNow())
            }
            engine.saveState()
            engine.updateStatus()
        })
    }

    private func send(packet: YoruSyncPacket, codec: YoruSyncCodec, inputPeer: Api.InputPeer) -> Signal<Bool, NoError> {
        guard let (name, data) = codec.encodeFile(packet) else {
            return .single(false)
        }
        return self.upload(source: .data(data), size: Int64(data.count))
        |> mapToSignal { [weak self] inputFile -> Signal<Bool, NoError> in
            guard let self, let inputFile else {
                return .single(false)
            }
            return self.send(file: inputFile, name: name, caption: "", delay: yoruSyncPacketDelay, inputPeer: inputPeer)
        }
    }

    private func upload(source: MultipartUploadSource, size: Int64?) -> Signal<Api.InputFile?, NoError> {
        return multipartUpload(network: self.network, postbox: self.postbox, source: source, encrypt: false, tag: nil, hintFileSize: size, hintFileIsLarge: false, forceNoBigParts: false)
        |> mapToSignal { result -> Signal<Api.InputFile, MultipartUploadError> in
            if case let .inputFile(inputFile) = result {
                return .single(inputFile)
            }
            return .complete()
        }
        |> take(1)
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.InputFile?, NoError> in
            return .single(nil)
        }
    }

    private func send(file: Api.InputFile, name: String, caption: String, delay: Int32, inputPeer: Api.InputPeer) -> Signal<Bool, NoError> {
        var flags: Int32 = 1 << 5
        var scheduleDate: Int32?
        if YoruGhostSettings.current(accountId: self.accountPeerId.toInt64()).suppressOnlineStatus {
            flags |= 1 << 10
            scheduleDate = Int32(yoruSyncNow()) + delay
        }
        var entities: [Api.MessageEntity]?
        if !caption.isEmpty {
            flags |= 1 << 3
            entities = [.messageEntitySpoiler(.init(offset: 0, length: Int32(caption.utf16.count)))]
        }
        let media = Api.InputMedia.inputMediaUploadedDocument(.init(flags: 1 << 4, file: file, thumb: nil, mimeType: "application/octet-stream", attributes: [.documentAttributeFilename(.init(fileName: name))], stickers: nil, videoCover: nil, videoTimestamp: nil, ttlSeconds: nil))
        let account = self.account
        return self.network.request(Api.functions.messages.sendMedia(flags: flags, peer: inputPeer, replyTo: nil, media: media, message: caption, transcriptionTimestamps: nil, randomId: Int64.random(in: Int64.min ... Int64.max), replyMarkup: nil, entities: entities, scheduleDate: scheduleDate, scheduleRepeatPeriod: nil, sendAs: nil, quickReplyShortcut: nil, effect: nil, allowPaidStars: nil, suggestedPost: nil))
        |> map { updates -> Bool in
            account?.stateManager.addUpdates(updates)
            return true
        }
        |> `catch` { _ -> Signal<Bool, NoError> in
            return .single(false)
        }
    }

    private func upload(key: String, inputPeer: Api.InputPeer) {
        guard let syncKey = self.key, let codec = self.codec, let dev = self.state?.dev, let messageId = yoruSyncMessageId(key) else {
            self.state?.uploaded(key)
            return
        }
        self.isUploading = true
        let mediaBox = self.postbox.mediaBox
        let file = TempBox.shared.tempFile(fileName: yoruSyncRandomId() + ".yoru")
        let maxFileSize = self.maxFileSize
        let prepared = self.postbox.transaction { transaction -> String? in
            return transaction.getMessage(messageId).flatMap { yoruSyncMainMedia($0) }.flatMap { mediaBox.completedResourcePath($0.resource) }
        }
        |> deliverOn(Queue.concurrentBackgroundQueue())
        |> map { path -> Int64? in
            guard let path, let size = fileSize(path), size <= maxFileSize, YoruSyncMediaCipher.encrypt(source: path, target: file.path, key: syncKey) else {
                return nil
            }
            return size
        }
        let uploaded = prepared
        |> mapToSignal { [weak self] size -> Signal<Bool, NoError> in
            guard let self, let size, let caption = codec.encode(YoruSyncMediaHeader(dev: dev, k: key, size: size)) else {
                return .single(false)
            }
            return self.upload(source: .tempFile(file), size: fileSize(file.path))
            |> mapToSignal { [weak self] inputFile -> Signal<Bool, NoError> in
                guard let self, let inputFile else {
                    return .single(false)
                }
                return self.send(file: inputFile, name: yoruSyncRandomId() + ".yoru", caption: caption, delay: yoruSyncMediaDelay, inputPeer: inputPeer)
            }
        }
        self.perform(uploaded, { engine, isSuccess in
            TempBox.shared.dispose(file)
            engine.isUploading = false
            if isSuccess {
                engine.state?.uploaded(key)
                engine.needsPoll = true
            } else {
                engine.state?.uploadFailed(key, now: yoruSyncNow())
            }
            engine.saveState()
            engine.updateStatus()
        })
    }

    private func downloadNext() {
        guard !self.isDownloading, let download = self.downloads.first, let key = self.key else {
            return
        }
        self.isDownloading = true
        let mediaBox = self.postbox.mediaBox
        let maxFileSize = self.maxFileSize
        guard let messageId = yoruSyncMessageId(download.key) else {
            self.finishDownload(download, isFinished: true)
            return
        }
        let target = self.postbox.transaction { transaction -> (message: Message, resource: MediaResource)? in
            guard let message = transaction.getMessage(messageId), message.yoruDeletedDate != nil, let (_, resource) = yoruSyncMainMedia(message), mediaBox.completedResourcePath(resource) == nil else {
                return nil
            }
            return (message, resource)
        }
        let result = target
        |> mapToSignal { target -> Signal<Bool, NoError> in
            guard let target, (download.file.size ?? 0) <= maxFileSize + 1024 * 1024 else {
                return .single(true)
            }
            let fetched = fetchedMediaResource(mediaBox: mediaBox, userLocation: .other, userContentType: .file, reference: .standalone(resource: download.file.resource))
            |> ignoreValues
            |> `catch` { _ -> Signal<Never, NoError> in
                return .complete()
            }
            |> map { _ -> Bool in
            }
            |> then(Signal<Bool, NoError> { subscriber in
                Queue.concurrentBackgroundQueue().async {
                    guard let path = mediaBox.completedResourcePath(download.file.resource) else {
                        subscriber.putNext(false)
                        subscriber.putCompletion()
                        return
                    }
                    let file = TempBox.shared.tempFile(fileName: "file")
                    if YoruSyncMediaCipher.decrypt(source: path, target: file.path, key: key), (try? FileManager.default.moveItem(atPath: file.path, toPath: mediaBox.storePathsForId(target.resource.id).complete)) != nil {
                        YoruDeletedMedia.shared(mediaBox: mediaBox).keep(message: target.message)
                    }
                    TempBox.shared.dispose(file)
                    let _ = mediaBox.removeCachedResources([download.file.resource.id], force: true).start()
                    subscriber.putNext(true)
                    subscriber.putCompletion()
                }
                return EmptyDisposable
            })
            return fetched
            |> timeout(60.0 * 60.0, queue: Queue.concurrentDefaultQueue(), alternate: .single(false))
        }
        self.perform(result, { engine, isFinished in
            engine.finishDownload(download, isFinished: isFinished)
        })
    }

    private func finishDownload(_ download: Download, isFinished: Bool) {
        self.isDownloading = false
        self.downloads.removeAll(where: { $0.postId == download.postId })
        if isFinished {
            self.state?.finish([download.postId])
        }
        self.saveState()
        self.updateStatus()
    }

    private func removePosts(channel: Api.InputChannel, now: Double) {
        guard let ids = self.state?.removablePosts(now: now).prefix(100), !ids.isEmpty else {
            return
        }
        let removed = Array(ids)
        let account = self.account
        let channelId = self.key?.channelId ?? 0
        let request = self.network.request(Api.functions.channels.deleteMessages(channel: channel, id: removed))
        |> map { result -> Bool in
            switch result {
            case let .affectedMessages(data):
                account?.stateManager.addUpdateGroups([.updateChannelPts(channelId: channelId, pts: data.pts, ptsCount: data.ptsCount)])
            }
            return true
        }
        |> `catch` { _ -> Signal<Bool, NoError> in
            return .single(false)
        }
        self.perform(request, { engine, isSuccess in
            if isSuccess {
                engine.state?.removed(removed)
                engine.saveState()
            }
        })
    }
}

private func yoruSyncInputPeer(_ peer: Peer?) -> (Api.InputPeer, Api.InputChannel)? {
    guard let peer = peer as? TelegramChannel, peer.participationStatus == .member, let inputPeer = apiInputPeer(peer), let inputChannel = apiInputChannel(peer) else {
        return nil
    }
    return (inputPeer, inputChannel)
}

private struct YoruSyncChannelPost {
    let id: Int32
    let date: Int32
    let text: String
    let file: TelegramMediaFile?

    init?(_ message: Api.Message) {
        guard case let .message(data) = message else {
            return nil
        }
        self.id = data.id
        self.date = data.date
        self.text = data.message
        if let media = data.media, case let .messageMediaDocument(media) = media, let document = media.document {
            self.file = telegramMediaFileFromApiDocument(document, altDocuments: media.altDocuments)
        } else {
            self.file = nil
        }
    }
}
