import Foundation

private let yoruSimilarLetters: [Unicode.Scalar: Unicode.Scalar] = [
    "0": "o",
    "\u{0430}": "a",
    "\u{0433}": "r",
    "\u{0435}": "e",
    "\u{043E}": "o",
    "\u{0440}": "p",
    "\u{0441}": "c",
    "\u{0443}": "y",
    "\u{0445}": "x",
    "\u{0455}": "s",
    "\u{0456}": "i",
    "\u{04AF}": "y",
    "\u{04BB}": "h",
    "\u{0501}": "d",
    "\u{051D}": "w",
    "\u{03B1}": "a",
    "\u{03BF}": "o",
    "\u{03C5}": "u",
    "\u{03B3}": "y",
]

private let yoruNameEndings = ["android", "app", "bot", "channel", "chat", "client", "desktop", "dev", "ios", "news", "official", "plugin", "support", "team"]

private func yoruNameWords(_ text: String, latin: Bool) -> [String] {
    let form = latin ? text.decomposedStringWithCompatibilityMapping : text.precomposedStringWithCompatibilityMapping
    var result = String.UnicodeScalarView()
    for original in form.unicodeScalars {
        let lower = latin && original == "\u{03A5}" ? "y" : original.properties.lowercaseMapping
        for scalar in lower.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .format, .nonspacingMark, .enclosingMark:
                continue
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber, .letterNumber, .otherNumber:
                result.append(latin ? yoruSimilarLetters[scalar] ?? scalar : scalar)
            default:
                result.append(" ")
            }
        }
    }
    return String(result).split(separator: " ").map(String.init)
}

private func yoruClaims(_ words: [String], name: String, inside: [String], endings: [String]) -> Bool {
    let joined = words.joined()
    if inside.contains(where: { joined.contains($0) }) {
        return true
    }
    return words.contains(where: { word in
        if word == name {
            return true
        }
        return word.hasPrefix(name) && endings.contains(where: { word.dropFirst(name.count).hasPrefix($0) })
    })
}

public func yoruClaimsName(_ text: String) -> Bool {
    return yoruClaims(yoruNameWords(text, latin: true), name: "yoru", inside: ["yorugram", "yoruhelp", "shxdw"], endings: yoruNameEndings)
        || yoruClaims(yoruNameWords(text, latin: false), name: "\u{0439}\u{043E}\u{0440}\u{0443}", inside: ["\u{0439}\u{043E}\u{0440}\u{0443}\u{0433}\u{0440}\u{0430}\u{043C}"], endings: [])
}
