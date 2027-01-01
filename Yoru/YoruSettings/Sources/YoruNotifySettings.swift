import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

private struct YoruPushToken: Codable {
    struct Keys: Codable {
        let auth: String
        let p256dh: String
    }

    let endpoint: String
    let keys: Keys

    var text: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) }
    }
}

public struct YoruBarkAddress: Equatable {
    public let server: String
    public let key: String

    public init?(text: String) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme == "https", url.user == nil, let host = url.host, let key = url.pathComponents.dropFirst().first(where: { $0 != "/" }), key.count >= 8, key.count <= 64, key.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) && $0.isASCII }) else {
            return nil
        }
        self.server = "https://" + host + (url.port.map { ":\($0)" } ?? "")
        self.key = key
    }

    public var text: String {
        return self.server + "/" + self.key
    }

    public func link(title: String, text: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func escaped(_ value: String) -> String {
            return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }
        return self.text + "/" + escaped(title) + "/" + escaped(text) + "?group=Yoru&id=yoru&isArchive=0&url=" + escaped("yoru://open")
    }
}

public struct YoruWebPushSubscription: Codable, Equatable {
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
        guard let text = yoruLinkValue(link, action: "push", name: "d"), let data = yoruWebPushData(text), let token = try? JSONDecoder().decode(YoruPushToken.self, from: data) else {
            return nil
        }
        self.init(endpoint: token.endpoint, p256dh: token.keys.p256dh, auth: token.keys.auth)
    }

    public func token(relay: String) -> String? {
        return YoruPushToken(endpoint: relay + "/w/" + yoruWebPushText(Data(self.endpoint.utf8)), keys: YoruPushToken.Keys(auth: self.auth, p256dh: self.p256dh)).text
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

private func yoruUnreadableKey() -> String {
    #if canImport(CryptoKit)
    return yoruWebPushText(P256.KeyAgreement.PrivateKey().publicKey.x963Representation)
    #else
    return "BEVLrcwNO7z4ieHcFSMrlrR1d_myLZxzo6OYKtn38_cw1VtfYAePVAkezxyhUUxvVw8dCyveSNcMZxmPkL74DZI"
    #endif
}

public final class YoruNotifySettings: @unchecked Sendable {
    public static let shared = YoruNotifySettings()

    public enum Mode: Int, CaseIterable {
        case connection = 0
        case bark = 3
        case web = 1
        case system = 2
    }

    private static let modeKey = "yoru.notify.mode"
    private static let reminderKey = "yoru.notify.reminder"
    private static let locationKey = "yoru.notify.location"
    private static let barkKey = "yoru.notifyWeb.bark"
    private static let barkTokenKey = "yoru.notifyWeb.barkToken"
    private static let subscriptionKey = "yoru.notifyWeb.subscription"
    private static let tokenKey = "yoru.notifyWeb.token"
    private static let rejectedKey = "yoru.notifyWeb.rejected"
    private static let pairingKey = "yoru.notifyWeb.pairing"
    private static let pairingTime = 3600

    private let store = YoruSettingsStore.shared
    private let lock = NSLock()
    private var isConnectedValue = false

    private init() {
        self.store.register(defaults: [YoruNotifySettings.reminderKey: true])
    }

    public var isConnected: Bool {
        get {
            self.lock.lock()
            defer { self.lock.unlock() }
            return self.isConnectedValue
        }
        set {
            self.lock.lock()
            self.isConnectedValue = newValue
            self.lock.unlock()
        }
    }

    public func waitForConnection(seconds: Double) async {
        let end = Date().addingTimeInterval(seconds)
        while self.keepsConnection && !self.isConnected && Date() < end {
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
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

    public var usesLocation: Bool {
        get {
            return self.store.bool(YoruNotifySettings.locationKey)
        }
        set {
            self.store.setBool(newValue, YoruNotifySettings.locationKey)
        }
    }

    public var bark: YoruBarkAddress? {
        return YoruBarkAddress(text: self.store.string(YoruNotifySettings.barkKey))
    }

    public func setBark(_ address: YoruBarkAddress?, lang: String) {
        let token = address.flatMap { address in
            return YoruPushToken(endpoint: address.link(title: "Yoru", text: yoruText("notify.message", lang)), keys: YoruPushToken.Keys(auth: yoruWebPushText(Data((0 ..< 16).map { _ in UInt8.random(in: 0 ... 255) })), p256dh: yoruUnreadableKey())).text
        }
        self.store.setSilently("", YoruNotifySettings.rejectedKey)
        self.store.setSilently(token ?? "", YoruNotifySettings.barkTokenKey)
        self.store.setString(address?.text ?? "", YoruNotifySettings.barkKey)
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
        switch self.mode {
        case .web:
            return YoruRemote.shared.pushRelay.flatMap { self.subscription?.token(relay: $0) }
        case .bark:
            let token = self.store.string(YoruNotifySettings.barkTokenKey)
            return self.bark == nil || token.isEmpty ? nil : token
        case .connection, .system:
            return nil
        }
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
        case .web, .bark:
            return self.chosenToken == nil || self.isRejected
        case .system:
            return false
        }
    }
}
