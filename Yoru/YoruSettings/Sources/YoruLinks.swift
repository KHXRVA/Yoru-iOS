import Foundation

public func yoruImprovedLinks(_ text: String) -> String {
    guard let detector = try? NSRegularExpression(pattern: "https?://[^\\s<>()]+", options: [.caseInsensitive]) else {
        return text
    }
    var result = text
    let matches = detector.matches(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length))
    for match in matches.reversed() {
        guard let range = Range(match.range, in: result), var components = URLComponents(string: String(result[range])), let host = components.host?.lowercased() else {
            continue
        }
        let updated: String
        switch host {
        case "twitter.com", "www.twitter.com", "x.com", "www.x.com":
            updated = "fixupx.com"
        case "reddit.com", "www.reddit.com":
            updated = "vxreddit.com"
        case "instagram.com", "www.instagram.com":
            updated = "kkclip.com"
        case "pixiv.net", "www.pixiv.net":
            updated = "phixiv.net"
        default:
            if host == "tiktok.com" || host.hasSuffix(".tiktok.com") {
                updated = String(host.dropLast("tiktok.com".count)) + "kktiktok.com"
            } else {
                continue
            }
        }
        components.host = updated
        if let string = components.string {
            result.replaceSubrange(range, with: string)
        }
    }
    return result
}
