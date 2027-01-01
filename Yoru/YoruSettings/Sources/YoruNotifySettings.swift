import Foundation

public struct YoruWebPushSubscription: Codable, Equatable {
    private struct Keys: Codable {
        let auth: String
        let p256dh: String
    }

    private struct Token: Codable {
        let endpoint: String
        let keys: Keys
    }

    private static let hostSuffix = ".push.apple.com"

    public let endpoint: String
    public let p256dh: String
    public let auth: String

    public init?(endpoint: String, p256dh: String, auth: String) {
        guard let url = URL(string: endpoint), url.scheme == "https", url.user == nil, url.port == nil, let host = url.host, ("." + host.lowercased()).hasSuffix(YoruWebPushSubscription.hostSuffix) else {
            return nil
        }
        guard let key = yoruWebPushData(p256dh), key.count == 65, key.first == 4, let secret = yoruWebPushData(auth), secret.count == 16 else {
            return nil
        }
        self.endpoint = endpoint
        self.p256dh = yoruWebPushText(key)
        self.auth = yoruWebPushText(secret)
    }

    public init?(link: URL) {
        guard let text = yoruLinkValue(link, action: "push", name: "d"), let data = yoruWebPushData(text), let token = try? JSONDecoder().decode(Token.self, from: data) else {
            return nil
        }
        self.init(endpoint: token.endpoint, p256dh: token.keys.p256dh, auth: token.keys.auth)
    }

    public func token(relay: String) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let value = Token(endpoint: relay + "/w/" + yoruWebPushText(Data(self.endpoint.utf8)), keys: Keys(auth: self.auth, p256dh: self.p256dh))
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }
}

public struct YoruChatLink: Equatable {
    public enum Peer: Equatable {
        case user(Int64)
        case group(Int64)
        case channel(Int64)
    }

    public let accountId: Int64?
    public let peer: Peer?
    public let messageId: Int32?
    public let threadId: Int64?

    public init?(link: URL) {
        guard link.scheme?.lowercased() == "yoru", link.host?.lowercased() == "open" else {
            return nil
        }
        func number(_ name: String) -> Int64? {
            return yoruLinkValue(link, action: "open", name: name).flatMap { Int64($0) }.flatMap { $0 > 0 ? $0 : nil }
        }
        self.accountId = number("u")
        self.messageId = number("m").flatMap { Int32(exactly: $0) }
        self.threadId = number("t")
        if let id = number("c") {
            self.peer = .channel(id)
        } else if let id = number("g") {
            self.peer = .group(id)
        } else {
            self.peer = number("p").map { .user($0) }
        }
    }
}

private func yoruLinkValue(_ link: URL, action: String, name: String) -> String? {
    guard link.scheme?.lowercased() == "yoru", link.host?.lowercased() == action else {
        return nil
    }
    return URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == name })?.value
}

private func yoruWebPushData(_ text: String) -> Data? {
    var value = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/").replacingOccurrences(of: "=", with: "")
    value += String(repeating: "=", count: (4 - value.count % 4) % 4)
    return Data(base64Encoded: value)
}

private func yoruWebPushText(_ data: Data) -> String {
    return data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}

public final class YoruNotifySettings: @unchecked Sendable {
    public static let shared = YoruNotifySettings()

    public enum Mode: Int, CaseIterable {
        case connection
        case web
        case system
    }

    private static let modeKey = "yoru.notify.mode"
    private static let reminderKey = "yoru.notify.reminder"
    private static let subscriptionKey = "yoru.notifyWeb.subscription"
    private static let tokenKey = "yoru.notifyWeb.token"
    private static let rejectedKey = "yoru.notifyWeb.rejected"
    private static let pairingKey = "yoru.notifyWeb.pairing"
    private static let pairingTime = 3600

    private let store = YoruSettingsStore.shared

    private init() {
        self.store.register(defaults: [YoruNotifySettings.reminderKey: true])
    }

    public var mode: Mode {
        get {
            return Mode(rawValue: self.store.int(YoruNotifySettings.modeKey)) ?? .connection
        }
        set {
            self.store.setInt(newValue.rawValue, YoruNotifySettings.modeKey)
        }
    }

    public var remindsWhenClosed: Bool {
        get {
            return self.store.bool(YoruNotifySettings.reminderKey)
        }
        set {
            self.store.setBool(newValue, YoruNotifySettings.reminderKey)
        }
    }

    public var subscription: YoruWebPushSubscription? {
        let text = self.store.string(YoruNotifySettings.subscriptionKey)
        return text.isEmpty ? nil : try? JSONDecoder().decode(YoruWebPushSubscription.self, from: Data(text.utf8))
    }

    public func setSubscription(_ value: YoruWebPushSubscription?) {
        let text = value.flatMap { try? JSONEncoder().encode($0) }.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        self.store.setSilently("", YoruNotifySettings.rejectedKey)
        self.store.setSilently("", YoruNotifySettings.pairingKey)
        self.store.setString(text, YoruNotifySettings.subscriptionKey)
    }

    public func beginPairing(now: Int = Int(Date().timeIntervalSince1970)) {
        self.store.setSilently("\(now)", YoruNotifySettings.pairingKey)
    }

    public func isPairing(now: Int = Int(Date().timeIntervalSince1970)) -> Bool {
        guard let time = Int(self.store.string(YoruNotifySettings.pairingKey)) else {
            return false
        }
        return now >= time && now - time < YoruNotifySettings.pairingTime
    }

    public var chosenToken: String? {
        guard self.mode == .web, let relay = YoruRemote.shared.pushRelay else {
            return nil
        }
        return self.subscription?.token(relay: relay)
    }

    public var registeredToken: String {
        get {
            return self.store.string(YoruNotifySettings.tokenKey)
        }
        set {
            self.store.setSilently(newValue, YoruNotifySettings.tokenKey)
        }
    }

    public var isRejected: Bool {
        let value = self.store.string(YoruNotifySettings.rejectedKey)
        return !value.isEmpty && value == self.chosenToken
    }

    public func setRejected(_ token: String?) {
        if self.store.string(YoruNotifySettings.rejectedKey) != token ?? "" {
            self.store.setString(token ?? "", YoruNotifySettings.rejectedKey)
        }
    }

    public var keepsConnection: Bool {
        if YoruRemote.shared.isOff(.background) {
            return false
        }
        switch self.mode {
        case .connection:
            return true
        case .web:
            return self.chosenToken == nil || self.isRejected
        case .system:
            return false
        }
    }
}
