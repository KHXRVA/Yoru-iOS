import Foundation
import CryptoKit
import YoruSettings

public enum YoruPluginTrust: Equatable {
    case verified
    case unknown
    case impostor
    case blocked(String)

    public var isInstallable: Bool {
        return self == .verified || self == .unknown
    }

    var isRunnable: Bool {
        return self.isInstallable || (self == .impostor && !YoruRemote.shared.isKnown)
    }
}

private func yoruPluginHash(_ source: String) -> String {
    return SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
}

private let yoruBuiltInPlugins = Set((yoruPluginCatalog("ru") + yoruPluginCatalog("en")).map(yoruPluginHash))

struct YoruPluginIdentity {
    let hash: String
    let claimsYoru: Bool

    init(source: String, info: YoruPluginInfo) {
        self.hash = yoruPluginHash(source)
        self.claimsYoru = info.claimsYoru
    }

    func trust(_ lang: String) -> YoruPluginTrust {
        switch YoruRemote.shared.pluginTrust(hash: self.hash, lang: lang) {
        case let .blocked(reason):
            return .blocked(reason)
        case .verified:
            return .verified
        case .unknown:
            if yoruBuiltInPlugins.contains(self.hash) {
                return .verified
            }
            return self.claimsYoru ? .impostor : .unknown
        }
    }
}

public func yoruPluginTrust(source: String, info: YoruPluginInfo, lang: String) -> YoruPluginTrust {
    return YoruPluginIdentity(source: source, info: info).trust(lang)
}
