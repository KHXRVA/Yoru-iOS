import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import UndoUI
import PresentationDataUtils

public let yoruPluginsDidChangeNotification = Notification.Name("YoruPluginsDidChange")

public final class YoruPluginManager: @unchecked Sendable {
    public static let shared = YoruPluginManager()

    public struct Installed {
        public let info: YoruPluginInfo
        public let isEnabled: Bool
        public let hasFailed: Bool
        public let settings: [YoruPluginSetting]
        public let commands: [String]
    }

    private let store = YoruPluginStore()
    private let queue = DispatchQueue(label: "org.yoru.plugins", qos: .userInitiated)
    private let lock = NSRecursiveLock()
    private var infos: [String: YoruPluginInfo] = [:]
    private var surfaces: [String: YoruPluginSurface] = [:]
    private var failed: Set<String> = []
    private var logs: [String: [String]] = [:]
    private var loaded: [String: YoruPlugin] = [:]
    private weak var context: AccountContext?
    private var isStarted = false

    private init() {
    }

    private func locked<T>(_ f: () -> T) -> T {
        self.lock.lock()
        defer { self.lock.unlock() }
        return f()
    }

    private func notify() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: yoruPluginsDidChangeNotification, object: nil)
        }
    }

    public func attach(context: AccountContext) {
        self.context = context
        if self.isStarted {
            return
        }
        self.isStarted = true
        for source in self.store.sources() {
            if let info = YoruPluginInfo(source: source) {
                self.locked { self.infos[info.id] = info }
                if self.store.isEnabled(info.id) {
                    self.load(info: info, source: source)
                }
            }
        }
    }

    public func list() -> [Installed] {
        return self.locked {
            return self.infos.values.sorted(by: { $0.name.lowercased() < $1.name.lowercased() }).map { info in
                let surface = self.surfaces[info.id]
                return Installed(info: info, isEnabled: self.store.isEnabled(info.id), hasFailed: self.failed.contains(info.id), settings: surface?.settings ?? [], commands: surface?.commands ?? [])
            }
        }
    }

    public func log(id: String) -> [String] {
        return self.locked { self.logs[id] ?? [] }
    }

    public func install(source: String) -> YoruPluginInfo? {
        guard let info = YoruPluginInfo(source: source), self.store.save(source: source, id: info.id) else {
            return nil
        }
        self.unload(id: info.id)
        self.store.setEnabled(true, info.id)
        self.locked {
            self.infos[info.id] = info
            self.logs[info.id] = nil
        }
        self.load(info: info, source: source)
        return info
    }

    public func setEnabled(_ value: Bool, id: String) {
        self.store.setEnabled(value, id)
        self.unload(id: id)
        if value, let source = self.store.source(id: id), let info = YoruPluginInfo(source: source) {
            self.load(info: info, source: source)
        }
        self.notify()
    }

    public func remove(id: String) {
        self.unload(id: id)
        self.store.remove(id: id)
        self.locked {
            self.infos[id] = nil
            self.logs[id] = nil
        }
        self.notify()
    }

    private func unload(id: String) {
        self.locked {
            self.surfaces[id] = nil
            self.failed.remove(id)
        }
        self.queue.async {
            self.loaded.removeValue(forKey: id)?.unload()
            self.updateHooks()
        }
    }

    private func load(info: YoruPluginInfo, source: String) {
        let language = self.context?.sharedContext.currentPresentationData.with({ $0 }).strings.baseLanguageCode ?? "en"
        let store = self.store
        let environment = YoruPluginEnvironment(
            language: language,
            loadValues: { store.values(id: info.id) },
            saveValues: { store.setValues($0, id: info.id) },
            send: { [weak self] dialogId, text in self?.send(dialogId: dialogId, text: text) },
            toast: { [weak self] text in self?.toast(title: info.name, text: text) },
            alert: { [weak self] title, text in self?.alert(title: title, text: text) },
            copy: { text in DispatchQueue.main.async { UIPasteboard.general.string = text } },
            open: { [weak self] url in self?.open(url: url) },
            log: { [weak self] text in self?.append(log: text, id: info.id) }
        )
        self.queue.async {
            let plugin = YoruPlugin(info: info, queue: self.queue, environment: environment)
            let isLoaded = plugin.load(source: source)
            self.loaded[info.id] = plugin
            self.locked {
                self.surfaces[info.id] = plugin.surface
                if isLoaded {
                    self.failed.remove(info.id)
                } else {
                    self.failed.insert(info.id)
                }
            }
            self.updateHooks()
            self.notify()
        }
    }

    private func updateHooks() {
        let surfaces = self.loaded.values.map { $0.surface }
        let hasSend = surfaces.contains(where: { $0.hasSend || !$0.commands.isEmpty })
        let hasMessage = surfaces.contains(where: { $0.hasMessage })
        let outgoing: (EnginePeer.Id, String) -> YoruOutgoingTextResult = { [weak self] peerId, text in
            return self?.processOutgoing(peerId: peerId, text: text) ?? .unchanged
        }
        let incoming: ([YoruIncomingMessage]) -> Void = { [weak self] messages in
            self?.received(messages)
        }
        YoruPluginHooks.shared.set(outgoing: hasSend ? outgoing : nil, incoming: hasMessage ? incoming : nil)
    }

    private func processOutgoing(peerId: EnginePeer.Id, text: String) -> YoruOutgoingTextResult {
        let dialogId = yoruDialogId(peerId)
        let result = Atomic<YoruOutgoingTextResult>(value: .unchanged)
        let semaphore = DispatchSemaphore(value: 0)
        self.queue.async {
            var current = text
            var isCancelled = false
            for plugin in self.loaded.values.sorted(by: { $0.info.id < $1.info.id }) where plugin.surface.hasSend || !plugin.surface.commands.isEmpty {
                guard let updated = plugin.processOutgoing(dialogId: dialogId, text: current) else {
                    isCancelled = true
                    break
                }
                current = updated
            }
            let _ = result.swap(isCancelled ? .cancel : (current == text ? .unchanged : .text(current)))
            semaphore.signal()
        }
        if semaphore.wait(timeout: .now() + 1.5) == .timedOut {
            self.toast(title: "Yoru", text: "Plugin timeout")
            return .unchanged
        }
        return result.with { $0 }
    }

    private func received(_ messages: [YoruIncomingMessage]) {
        self.queue.async {
            for plugin in self.loaded.values where plugin.surface.hasMessage {
                for message in messages {
                    plugin.received(YoruPluginMessage(id: message.id, dialogId: message.dialogId, authorId: message.authorId, authorName: message.authorName, text: message.text, isOutgoing: message.isOutgoing))
                }
            }
        }
    }

    public func menuItems() -> [YoruPluginMenuItem] {
        return self.locked {
            return self.surfaces.sorted(by: { $0.key < $1.key }).flatMap { id, surface in
                return surface.menu.enumerated().map { YoruPluginMenuItem(pluginId: id, index: $0.offset, title: $0.element) }
            }
        }
    }

    public func press(menuItem: YoruPluginMenuItem, message: YoruPluginMessage) {
        self.queue.async {
            self.loaded[menuItem.pluginId]?.pressMenu(index: menuItem.index, message: message)
        }
    }

    public func value(id: String, key: String) -> Any? {
        let defaults = self.locked { self.surfaces[id]?.defaults ?? "{}" }
        for text in [self.store.values(id: id), defaults] {
            if let data = text.data(using: .utf8), let values = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let value = values[key] {
                return value
            }
        }
        return nil
    }

    public func setValue(_ value: Any, id: String, key: String) {
        self.store.setValue(value, id: id, key: key)
        self.queue.async {
            self.loaded[id]?.change(key: key, value: value)
        }
    }

    public func press(id: String, key: String) {
        self.queue.async {
            self.loaded[id]?.press(key: key)
        }
    }

    private func append(log: String, id: String) {
        self.locked {
            var lines = self.logs[id] ?? []
            lines.append(log)
            if lines.count > 200 {
                lines.removeFirst(lines.count - 200)
            }
            self.logs[id] = lines
        }
        self.notify()
    }

    private func send(dialogId: Int64, text: String) {
        DispatchQueue.main.async {
            guard let context = self.context else {
                return
            }
            let value = EnginePeer.Id.Id._internalFromInt64Value(abs(dialogId))
            let candidates: [EnginePeer.Id]
            if dialogId > 0 {
                candidates = [EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: value)]
            } else {
                candidates = [EnginePeer.Id(namespace: Namespaces.Peer.CloudChannel, id: value), EnginePeer.Id(namespace: Namespaces.Peer.CloudGroup, id: value)]
            }
            let _ = (context.engine.data.get(EngineDataMap(candidates.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
            |> deliverOnMainQueue).start(next: { peers in
                guard let peerId = candidates.first(where: { peers[$0].flatMap({ $0 }) != nil }) else {
                    return
                }
                let signal = YoruPluginHooks.shared.skippingOutgoing {
                    return enqueueMessages(account: context.account, peerId: peerId, messages: [.message(text: text, attributes: [], inlineStickers: [:], mediaReference: nil, threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])])
                }
                let _ = signal.start()
            })
        }
    }

    private func toast(title: String, text: String) {
        DispatchQueue.main.async {
            guard let context = self.context else {
                return
            }
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            context.sharedContext.mainWindow?.present(UndoOverlayController(presentationData: presentationData, content: .info(title: title, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }), on: .root)
        }
    }

    private func alert(title: String, text: String) {
        DispatchQueue.main.async {
            guard let context = self.context else {
                return
            }
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            context.sharedContext.mainWindow?.present(textAlertController(context: context, title: title, text: text, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), on: .root)
        }
    }

    private func open(url: String) {
        DispatchQueue.main.async {
            guard let context = self.context, let parsed = URL(string: url), ["https", "http", "tg"].contains(parsed.scheme ?? "") else {
                return
            }
            context.sharedContext.applicationBindings.openUrl(url)
        }
    }
}
