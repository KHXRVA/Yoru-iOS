import Foundation

public final class YoruRemote: @unchecked Sendable {
    public static let shared = YoruRemote()

    public static let didChangeNotification = Notification.Name("YoruRemoteDidChange")

    public enum Feature: String {
        case sync
        case plugins
        case background
        case reactions
        case links
        case premium
        case shots
    }

    public struct Badge: Equatable {
        public let icon: String
        public let color: UInt32
        public let ru: String
        public let en: String

        public func text(_ lang: String) -> String {
            return lang.hasPrefix("ru") ? self.ru : self.en
        }
    }

    public struct News: Equatable {
        public let id: String
        public let title: String
        public let text: String
        public let url: String
    }

    public enum PluginTrust: Equatable {
        case unknown
        case verified
        case blocked(String)
    }

    private struct Lossy<T: Decodable>: Decodable {
        let value: T?

        init(from decoder: Decoder) throws {
            self.value = try? T(from: decoder)
        }
    }

    private struct BlockedPlugin: Decodable {
        let h: String
        let ru: String?
        let en: String?
    }

    private struct Plugins: Decodable {
        let ok: Lossy<[Lossy<String>]>?
        let bad: Lossy<[Lossy<BlockedPlugin>]>?
    }

    private struct Config: Decodable {
        struct BadgeItem: Decodable {
            let id: String
            let icon: String
            let color: String
            let ru: String
            let en: String
        }

        struct NewsText: Decodable {
            let title: String
            let text: String
        }

        struct NewsItem: Decodable {
            let id: String
            let os: [String]
            let from: Int
            let until: Int
            let url: String
            let ru: NewsText
            let en: NewsText
            let only: [Int64]?
        }

        struct Version: Decodable {
            let build: Int
            let name: String
            let url: String
            let ru: String
            let en: String
            let only: [Int64]?
        }

        struct Off: Decodable {
            let f: String
            let os: [String]
            let min: Int
            let max: Int
            let until: Int
            let ru: String
            let en: String
            let only: [Int64]?
        }

        let t: Int
        let bots: [String]
        let support: String
        let badges: [BadgeItem]
        let people: [String: [Int64]]
        let news: [NewsItem]
        let versions: [String: Version]
        let off: [Off]
        let plugins: Lossy<Plugins>?
        let push: Lossy<String>?
    }

    private static let key = "yoru.remote"
    private static let certificateKey = "yoru.remote.certificate"
    private static let system = "ios"
    private static let defaultBot = "YoruHelp_bot"

    private let store = YoruSettingsStore.shared
    private let lock = NSLock()
    private var config: Config?
    private var badges: [Int64: Badge] = [:]
    private var verifiedPlugins: Set<String> = []
    private var blockedPlugins: [String: BlockedPlugin] = [:]
    private var accounts: Set<Int64> = []

    public var build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0

    private init() {
        if let config = YoruRemote.parse(Data(self.store.string(YoruRemote.key).utf8)) {
            self.apply(config)
        }
    }

    private static func parse(_ data: Data) -> Config? {
        return try? JSONDecoder().decode(Config.self, from: data)
    }

    private func apply(_ config: Config) {
        var badges: [Int64: Badge] = [:]
        for item in config.badges.reversed() {
            let badge = Badge(icon: item.icon, color: UInt32(item.color, radix: 16) ?? 0xe5383b, ru: item.ru, en: item.en)
            for id in config.people[item.id] ?? [] {
                badges[id] = badge
            }
        }
        let verified = config.plugins?.value?.ok?.value?.compactMap { $0.value } ?? []
        let blocked = config.plugins?.value?.bad?.value?.compactMap { $0.value } ?? []
        self.lock.lock()
        self.config = config
        self.badges = badges
        self.verifiedPlugins = Set(verified)
        self.blockedPlugins = Dictionary(blocked.map { ($0.h, $0) }, uniquingKeysWith: { first, _ in first })
        self.lock.unlock()
    }

    private func current() -> (config: Config?, accounts: Set<Int64>) {
        self.lock.lock()
        defer { self.lock.unlock() }
        return (self.config, self.accounts)
    }

    public func addAccount(_ id: Int64) {
        self.lock.lock()
        self.accounts.insert(id)
        self.lock.unlock()
    }

    public var isKnown: Bool {
        return self.current().config != nil
    }

    public var certificate: Int {
        return Int(self.store.string(YoruRemote.certificateKey)) ?? 0
    }

    @discardableResult
    public func update(_ data: Data, certificate: Int, now: Int = Int(Date().timeIntervalSince1970)) -> Bool {
        guard let text = String(data: data, encoding: .utf8), let config = YoruRemote.parse(data), config.t <= now + 86400 else {
            return false
        }
        if let previous = self.current().config, config.t < previous.t {
            return false
        }
        self.store.setSilently("\(certificate)", YoruRemote.certificateKey)
        if text != self.store.string(YoruRemote.key) {
            self.apply(config)
            self.store.setSilently(text, YoruRemote.key)
        }
        NotificationCenter.default.post(name: YoruRemote.didChangeNotification, object: nil)
        return true
    }

    public var bots: [String] {
        var result = self.current().config?.bots.filter { !$0.isEmpty } ?? []
        if !result.contains(YoruRemote.defaultBot) {
            result.append(YoruRemote.defaultBot)
        }
        return result
    }

    public var support: String {
        return self.current().config.flatMap { $0.support.isEmpty ? nil : $0.support } ?? YoruRemote.defaultBot
    }

    public var pushRelay: String? {
        guard let text = self.current().config?.push?.value, let url = URL(string: text), url.scheme == "https", url.host != nil, url.query == nil, url.fragment == nil else {
            return nil
        }
        return text.hasSuffix("/") ? String(text.dropLast()) : text
    }

    public func badge(id: Int64) -> Badge? {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.badges[id]
    }

    public func pluginTrust(hash: String, lang: String) -> PluginTrust {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let item = self.blockedPlugins[hash] {
            return .blocked((lang.hasPrefix("ru") ? item.ru : item.en) ?? "")
        }
        return self.verifiedPlugins.contains(hash) ? .verified : .unknown
    }

    private func isShown(_ only: [Int64]?, _ accounts: Set<Int64>) -> Bool {
        return only.map { !accounts.isDisjoint(with: $0) } ?? true
    }

    public func news(lang: String, now: Int = Int(Date().timeIntervalSince1970)) -> [News] {
        let (config, accounts) = self.current()
        guard let config else {
            return []
        }
        let isRussian = lang.hasPrefix("ru")
        var result: [News] = []
        if let version = config.versions[YoruRemote.system], version.build > self.build, self.isShown(version.only, accounts) {
            let title = yoruText("remote.version", lang).replacingOccurrences(of: "{name}", with: version.name)
            let text = (isRussian ? version.ru : version.en).split(separator: "\n").joined(separator: " ")
            result.append(News(id: "yoru-version-\(version.build)", title: title, text: text, url: version.url))
        }
        for item in config.news where item.os.contains(YoruRemote.system) && item.from <= now && item.until > now && self.isShown(item.only, accounts) {
            let text = isRussian ? item.ru : item.en
            result.append(News(id: "yoru-\(item.id)-\(item.from)", title: text.title, text: text.text, url: item.url))
        }
        return result
    }

    private func off(_ feature: Feature, now: Int) -> Config.Off? {
        let (config, accounts) = self.current()
        return config?.off.first(where: { item in
            return item.f == feature.rawValue && item.os.contains(YoruRemote.system) && item.until > now && self.build >= item.min && (item.max == 0 || self.build <= item.max) && self.isShown(item.only, accounts)
        })
    }

    public func isOff(_ feature: Feature, now: Int = Int(Date().timeIntervalSince1970)) -> Bool {
        return self.off(feature, now: now) != nil
    }

    public func offText(_ feature: Feature, lang: String, now: Int = Int(Date().timeIntervalSince1970)) -> String? {
        guard let item = self.off(feature, now: now) else {
            return nil
        }
        let text = lang.hasPrefix("ru") ? item.ru : item.en
        return text.isEmpty ? yoruText("remote.off", lang) : text
    }
}
