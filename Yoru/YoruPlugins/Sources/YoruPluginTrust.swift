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

private let yoruFormerPlugins: Set<String> = [
    "9491d7cc6a739a25bbf43627e033b99fb011ca49bc9a75691593002b87f430fe",
    "61d295ffce537ea717ec56589d979fd377e7825c839539b0a5710c013cf7219c",
    "d83e825f055371dda0379f4f97f108beffa09bd14319caca14744bf2314ae89c",
    "ddb6a7a31da1c29350475534cd531d6eb6b286e05308f156aae976ebb28fa5cb",
    "2296c2fcda5a9038d0c594e4dcd02bd9128b881a1d0c18b2c6c0faff49eff501",
    "63e28b10ac8053a0f6f8e7e6e1acecb34d1a7f85226ae3acb5e9f7eea49dd159",
    "f16e5ee773cd213e63bc68b950981e9d2592e34af932be5a6317623794fb191f",
    "4ffae56c1856b11955ef996223c83e6d0ae07f6514465d63794ac9fec75e411e",
    "eab79f7fd58c10092b20c2f8a9bb24d59acff4095b69d844e46af987ce1563b8",
    "984fca6e5abfac88580241230bf062204c3fd5d3db1c886766712432e2643cf1",
    "b45421806686fd47892f7f209dd1bac4f6a87372f8621e65ee10e077072cdac0",
    "9d43bfa8a7c020a4fdbb8bb0d372050dd8fa9bb8e0df50e9d2712bffb48ad6de",
    "2b0978cce240a497a96f217cc2e4f809b328a958bded7bc365bdab6386f0acc3",
    "dcd6111e31d6f03afe410b04f948dd65ab195f1cc2b3df3503884e757a0d849e",
    "5118efdb3e0c5578d37ea86042b2eed4e49d54bf69cd9b8354cadcb6f68be7d6",
    "360bc668370269bff24c0c2c18665bcffaa3b022fc3bbf8bdf8064887e30ddf6",
]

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
            if yoruFormerPlugins.contains(self.hash) {
                return .verified
            }
            return self.claimsYoru ? .impostor : .unknown
        }
    }
}

public func yoruPluginTrust(source: String, info: YoruPluginInfo, lang: String) -> YoruPluginTrust {
    return YoruPluginIdentity(source: source, info: info).trust(lang)
}
