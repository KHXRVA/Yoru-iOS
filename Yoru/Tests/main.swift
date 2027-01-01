import Foundation
import YoruSettings
import SGAppGroupIdentifier

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    if !condition() {
        failures += 1
        print("FAILED \(name)")
    }
}

let dataFolder = yoruAppGroupUrl()
check(!yoruHasAppGroup && dataFolder?.lastPathComponent == "YoruData", "data folder without an app group")
check(dataFolder.map { FileManager.default.fileExists(atPath: $0.path) } == true && yoruSharedDefaults() === UserDefaults.standard, "storage without an app group")

let filters = YoruFilters.shared
let channel: Int64 = -100500
let word = YoruFilter(id: "0b7c4a30-1111-4222-8333-444455556666", text: "casino")
filters.save(word)
check(filters.matches("Best CASINO here", dialogId: channel, cacheKey: "1"), "case insensitive match")
check(!filters.matches("hello", dialogId: channel, cacheKey: "2"), "no match")
filters.setExcluded(true, filterId: word.id, dialogId: channel)
check(!filters.matches("casino", dialogId: channel, cacheKey: "3"), "exclusion")
check(filters.matches("casino", dialogId: 5, cacheKey: "4"), "exclusion is per chat")
filters.setExcluded(false, filterId: word.id, dialogId: channel)
let reversed = YoruFilter(id: "0b7c4a30-1111-4222-8333-444455557777", text: "^news", reversed: true, dialogId: 77)
filters.save(reversed)
check(filters.matches("other", dialogId: 77, cacheKey: "5"), "reversed hides everything else")
check(!filters.matches("intro\nNews today", dialogId: 77, cacheKey: "6"), "multiline anchor")
check(!filters.matches("other", dialogId: 78, cacheKey: "7"), "chat filter stays in its chat")
check(!YoruFilter(text: "(").isValid, "broken expression")
check(YoruFilter(text: "<type>1</type>").isValid, "type tag")
guard let exported = filters.exportText() else {
    fatalError("export")
}
check(exported.contains("\"version\" : 2"), "export version")
filters.remove(id: word.id)
filters.remove(id: reversed.id)
check(!filters.matches("casino", dialogId: channel, cacheKey: "8"), "removed")
check(filters.importText(exported) == 2, "import restores both")
check(filters.importText(exported) == 0, "second import changes nothing")
let desktop = """
{"version":2,"filters":[{"caseInsensitive":false,"dialogId":null,"enabled":true,"reversed":false,"text":"Spam","id":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"},{"caseInsensitive":true,"dialogId":-42,"enabled":true,"reversed":false,"text":"ad","id":"aaaaaaaa-bbbb-cccc-dddd-ffffffffffff"}],"exclusions":[{"dialogId":-42,"filterId":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"}],"removeFiltersById":null,"removeExclusions":null,"peers":{"-42":"name"}}
"""
check(filters.importText(desktop) == 3, "desktop file")
check(filters.matches("Spam", dialogId: 1, cacheKey: "9"), "desktop shared filter")
check(!filters.matches("spam", dialogId: 1, cacheKey: "10"), "desktop case sensitivity")
check(filters.importText("{}") == nil && filters.importText("text") == nil, "bad import")

let hiddenUnread = YoruHiddenUnread.shared
hiddenUnread.add([5, 6, 7], accountId: 1, peerId: -2, readId: 5)
check(hiddenUnread.count(accountId: 1, peerId: -2, readId: 0) == 2, "hidden unread skips read messages")
check(hiddenUnread.count(accountId: 1, peerId: -2, readId: 6) == 1 && hiddenUnread.count(accountId: 1, peerId: -2, readId: 7) == 0, "hidden unread follows the read position")
check(hiddenUnread.count(accountId: 3, peerId: -2, readId: 0) == 0, "hidden unread is per account")
check(hiddenUnread.peerIds(accountId: 1) == [-2] && hiddenUnread.peerIds(accountId: 3).isEmpty, "chats with hidden unread")
hiddenUnread.reload()
check(hiddenUnread.count(accountId: 1, peerId: -2, readId: 0) == 2, "hidden unread is stored")
hiddenUnread.remove(7, peerId: -2)
check(hiddenUnread.count(accountId: 1, peerId: -2, readId: 0) == 1, "deleted message leaves the counter")
filters.save(word)
check(hiddenUnread.count(accountId: 1, peerId: -2, readId: 0) == 0, "changed filters reset the counter")
filters.remove(id: word.id)

filters.setShadowBanned(true, 9)
check(filters.isShadowBanned(9) && filters.shadowBannedIds == [9], "shadow ban")
filters.setShadowBanned(false, 9)
check(!filters.isShadowBanned(9), "shadow ban removed")

check(YoruCleanText("caf\u{0065}\u{0301}") == nil, "normal accents stay")
if let clean = YoruCleanText("a\u{0301}\u{0302}\u{0303}\u{0304}b \u{1F600}c") {
    check(clean.text == "ab \u{1F600}c", "zalgo removed")
    check(clean.offset(0) == 0 && clean.offset(5) == 1 && clean.offset(9) == 5, "offsets move with the text")
} else {
    check(false, "zalgo found")
}
check(YoruCleanText("\u{1000}\u{103D}\u{103E}\u{102D}\u{102F}\u{1037}") == nil, "burmese stays")
check(YoruCleanText("\u{0E2A}\u{0E47}\u{0E47}\u{0E47}\u{0E47}\u{0E47}\u{0E47}\u{0E47}x")?.text == "\u{0E2A}x", "thai zalgo removed")
check(yoruCleanTitle("a\u{202E}b\u{0301}\u{0302}\u{0303}") == "a\u{202E}b\u{0301}\u{0302}\u{0303}", "names stay while the switch is off")
YoruFlag.filterZalgo.set(true)
check(yoruCleanTitle("a\u{202E}b\u{0301}\u{0302}\u{0303}") == "ab", "names are cleaned")
check(yoruCleanTitle("\u{0301}\u{0302}\u{0303}") == "\u{2060}", "a name never becomes empty")
check(yoruCleanName(nil) == nil && yoruCleanName("") == "", "missing names stay")
YoruFlag.filterZalgo.set(false)

let reactions = YoruPinnedReactions.shared
check(reactions.reactions(isChannel: true) == [.emoji("\u{1F44D}"), .emoji("\u{2764}"), .emoji("\u{1F525}")], "default pinned reactions")
reactions.setReactions([.emoji("\u{1F525}"), .custom(-5), .emoji("\u{2764}\u{FE0F}"), .custom(7), .custom(7)], isChannel: true)
check(reactions.reactions(isChannel: true) == [.emoji("\u{1F525}"), .custom(-5), .emoji("\u{2764}\u{FE0F}"), .custom(7)], "pinned reactions")
reactions.setReactions([], isChannel: true)
check(reactions.reactions(isChannel: true).isEmpty, "no pinned reactions")
reactions.setReactions([.emoji("\u{1F525}"), .custom(1), .custom(2)], isChannel: true)
check(reactions.active(isChannel: true).isEmpty, "pinned reactions are off by default")
YoruFlag.pinnedReactionsInChannels.set(true)
check(reactions.active(isChannel: true).count == 3, "pinned reactions on")

let remote = YoruRemote.shared
remote.build = 30
check(remote.support == "YoruHelp_bot" && remote.bots == ["YoruHelp_bot"] && remote.news(lang: "ru").isEmpty && !remote.isOff(.sync), "no remote settings yet")
let remoteText = """
{"v": 1, "n": 4, "t": 1000, "bots": ["Second"], "server": "", "support": "Second",
"badges": [{"id": "dev", "icon": "torii", "color": "E5383B", "ru": "{name} р", "en": "{name} e"}, {"id": "sup", "icon": "heart", "color": "B57BFF", "ru": "п", "en": "s"}],
"people": {"dev": [12], "sup": [12, 34, -1005], "gone": [5]},
"news": [
{"id": "n1", "os": ["ios", "win"], "from": 900, "until": 2000, "url": "", "ru": {"title": "Р", "text": "т"}, "en": {"title": "E", "text": "t"}},
{"id": "n2", "os": ["android"], "from": 900, "until": 2000, "url": "", "ru": {"title": "Р", "text": "т"}, "en": {"title": "E", "text": "t"}},
{"id": "n3", "os": ["ios"], "from": 900, "until": 2000, "url": "", "only": [77], "ru": {"title": "Р", "text": "т"}, "en": {"title": "E", "text": "t"}}],
"versions": {"ios": {"build": 31, "name": "1.2", "url": "https://t.me/a", "ru": "раз\\nдва", "en": "one"}},
"off": [
{"f": "links", "os": ["ios"], "min": 20, "max": 30, "until": 2000, "ru": "", "en": "broken"},
{"f": "sync", "os": ["ios"], "min": 0, "max": 29, "until": 2000, "ru": "", "en": ""},
{"f": "plugins", "os": ["win"], "min": 0, "max": 0, "until": 2000, "ru": "", "en": ""},
{"f": "shots", "os": ["ios"], "min": 0, "max": 0, "until": 2000, "ru": "", "en": "", "only": [77]}]}
"""
check(remote.update(Data(remoteText.utf8), certificate: 2, now: 1000) && remote.certificate == 2, "remote settings are accepted")
check(remote.badge(id: 12)?.icon == "torii" && remote.badge(id: 34)?.color == 0xb57bff && remote.badge(id: -1005)?.text("en") == "s" && remote.badge(id: 5) == nil, "badges")
check(remote.bots == ["Second", "YoruHelp_bot"] && remote.support == "Second", "bots")
let news = remote.news(lang: "ru", now: 1000)
check(news.map { $0.id } == ["yoru-version-31", "yoru-n1-900"] && news[0].text == "раз два" && news[0].title.contains("1.2") && news[1].title == "Р", "news")
check(remote.news(lang: "en", now: 2000).count == 1, "news end in time")
check(remote.isOff(.links, now: 1000) && !remote.isOff(.links, now: 2000) && !remote.isOff(.sync, now: 1000) && !remote.isOff(.plugins, now: 1000) && !remote.isOff(.shots, now: 1000), "remote switches")
check(remote.offText(.links, lang: "en", now: 1000) == "broken" && remote.offText(.links, lang: "ru", now: 1000) == yoruText("remote.off", "ru"), "remote switch texts")
remote.addAccount(77)
check(remote.isOff(.shots, now: 1000) && remote.news(lang: "ru", now: 1000).count == 3, "only for chosen accounts")
remote.build = 31
check(!remote.isOff(.links, now: 1000) && remote.news(lang: "ru", now: 1000).count == 2, "a new build")
check(!remote.update(Data("broken".utf8), certificate: 2, now: 1000) && !remote.update(Data(remoteText.replacingOccurrences(of: "1000", with: "999").utf8), certificate: 2, now: 1000) && remote.badge(id: 34) != nil, "broken and old settings are ignored")
check(!remote.update(Data(remoteText.replacingOccurrences(of: "1000", with: "999999999").utf8), certificate: 2, now: 1000), "settings from the future are ignored")
let pluginsText = remoteText.replacingOccurrences(of: "\"off\": [", with: "\"plugins\": {\"ok\": [\"aa\", 5, \"bb\"], \"bad\": [{\"h\": \"bb\", \"ru\": \"р\", \"en\": \"e\"}, {\"ru\": \"x\"}, \"cc\", {\"h\": \"dd\"}]}, \"off\": [")
check(remote.pluginTrust(hash: "aa", lang: "ru") == .unknown, "no plugin list yet")
check(remote.update(Data(pluginsText.utf8), certificate: 2, now: 1000) && remote.pluginTrust(hash: "aa", lang: "ru") == .verified && remote.pluginTrust(hash: "bb", lang: "ru") == .blocked("р") && remote.pluginTrust(hash: "bb", lang: "de") == .blocked("e") && remote.pluginTrust(hash: "cc", lang: "ru") == .unknown && remote.pluginTrust(hash: "dd", lang: "ru") == .blocked(""), "plugin list")
check(remote.update(Data(remoteText.replacingOccurrences(of: "\"off\": [", with: "\"plugins\": [1], \"off\": [").utf8), certificate: 2, now: 1000) && remote.badge(id: 34) != nil && remote.pluginTrust(hash: "aa", lang: "ru") == .unknown, "a broken plugin list keeps the rest")
let far = Int(Date().timeIntervalSince1970) + 1000
YoruFlag.localPremium.set(true)
check(YoruFlag.localPremium.isOn, "flag before the remote switch")
remote.update(Data(remoteText.replacingOccurrences(of: "\"f\": \"links\"", with: "\"f\": \"premium\"").replacingOccurrences(of: "\"max\": 30, \"until\": 2000", with: "\"max\": 0, \"until\": \(far)").utf8), certificate: 2, now: 1000)
check(!YoruFlag.localPremium.isOn && YoruFlag.localPremium.isChosen, "a remote switch keeps the choice")
YoruFlag.localPremium.set(false)

let ghost = YoruGhostSettings.shared
check(!ghost.isGhostModeActive && !ghost.suppressReadMessages, "ghost is off by default")
ghost.applyFocus(true)
check(!ghost.isGhostModeActive, "Focus is ignored while the switch is off")
YoruFlag.ghostByFocus.set(true)
ghost.applyFocus(true)
check(ghost.isGhostModeActive && ghost.suppressReadMessages && ghost.suppressOnlineStatus, "Focus turns ghost on")
ghost.applyFocus(false)
check(!ghost.isGhostModeActive, "Focus turns ghost off")
ghost.setGhostModeActive(true)
ghost.applyFocus(true)
ghost.applyFocus(false)
check(ghost.isGhostModeActive, "Focus keeps ghost that was already on")

check(YoruGhostSettings.current(accountId: 11) === ghost && YoruGhostSettings.active.count == 1, "one ghost for all accounts by default")
YoruFlag.ghostPerAccount.set(true)
let first = YoruGhostSettings.current(accountId: 11)
let second = YoruGhostSettings.current(accountId: 12)
first.setGhostModeActive(true)
check(first.suppressReadMessages && !second.isGhostModeActive, "accounts keep their own ghost")
check(YoruGhostSettings.active.count == 2 && YoruGhostSettings.current(accountId: 11) === first, "known accounts")
check(YoruGhostSettings.current(accountId: nil) === ghost, "login screen uses the shared ghost")
YoruFlag.ghostPerAccount.set(false)
check(YoruGhostSettings.current(accountId: 12).isGhostModeActive, "shared ghost comes back")

YoruExclusions.shared.setMode(.always, kind: .read, peerId: 3)
check(YoruExclusions.shared.mode(.read, peerId: 3) == .always && YoruExclusions.shared.mode(.typing, peerId: 3) == .default, "exclusions")
YoruExclusions.shared.setMode(.default, kind: .read, peerId: 3)
check(!YoruExclusions.shared.hasAny(.read), "exclusion removed")

check(YoruFlag.keepOneTimeMedia.isOn && !YoruFlag.streamerMode.isOn, "flag defaults")
check(YoruGeneralSettings.shared.voiceBitrate == 128 && YoruGeneralSettings.shared.disableAds, "general defaults")
check(YoruDeletedSettings.shared.mark == "\u{1F9F9}" && YoruMediaKind.allCases.allSatisfy { YoruDeletedSettings.shared.saves($0) }, "deleted defaults")
check(yoruText("filters", "ru") == "\u{0424}\u{0438}\u{043B}\u{044C}\u{0442}\u{0440}\u{044B}" && yoruText("filters", "de") == "Filters", "texts")

check(yoruImprovedLinks("see https://x.com/a/status/1?s=2 and https://vm.tiktok.com/q") == "see https://fixupx.com/a/status/1?s=2 and https://vm.kktiktok.com/q", "links")
check(yoruImprovedLinks("https://example.com x.com") == "https://example.com x.com", "other links stay")

let header = "// @id demo.one\n// @name Demo\n// @permissions send, network\n\nyoru.log(1)"
let info = YoruPluginInfo(source: header)
check(info?.id == "demo.one" && info?.permissions == [.send, .network] && info?.version == "1.0", "plugin header")
check(YoruPluginInfo(source: "// @name X\n") == nil && YoruPluginInfo(source: "// @id ../x\n// @name X") == nil, "bad plugin header")
let claimedNames = ["YoruGram", "@YoruGram", "Yoru", "yoru", "YorugramChat", "@YorugramChat", "YoruHelp", "@YoruHelp_bot", "Yoru Gram", "Y o r u G r a m", "y.o.r.u.gram", "Y\u{043E}rugram", "\u{0423}\u{043E}ru", "Y0ruGram", "Yoru Team", "YoruTeam", "yoru_official", "by Yoru", "\u{041F}\u{043B}\u{0430}\u{0433}\u{0438}\u{043D} \u{043E}\u{0442} Yoru", "\u{041F}\u{0440}\u{043E}\u{0432}\u{0435}\u{0440}\u{043A}\u{0430} Yoru", "\u{0419}\u{043E}\u{0440}\u{0443}", "\u{0419}\u{043E}\u{0440}\u{0443}\u{0413}\u{0440}\u{0430}\u{043C}", "\u{0439}\u{043E}\u{0440}\u{0443} \u{0433}\u{0440}\u{0430}\u{043C}", "\u{FF39}\u{FF4F}\u{FF52}\u{FF55}\u{FF27}\u{FF52}\u{FF41}\u{FF4D}", "Yo\u{200B}ru", "Y\u{00F6}rugram", "shxdw", "@shxdw, @other", "YORU", "Yoru!", "YoruPlugins", "\u{1D418}\u{1D428}\u{1D42B}\u{1D42E}\u{1D406}\u{1D42B}\u{1D41A}\u{1D426}", "\u{03A5}\u{03BF}ru"]
let ordinaryNames = ["", "@someone", "Yoruichi", "Yoruba", "AyuGram", "exteraGram", "@mihailkotovski", "\u{041F}\u{043E}\u{0433}\u{043E}\u{0434}\u{0430}", "your plugin", "Your name", "shadow", "Mayor U", "\u{0439}\u{043E}\u{0440}\u{0443}\u{043C}", "Yor", "@immat0x1", "YoRHa", "Kaoru"]
check(claimedNames.filter { !yoruClaimsName($0) }.isEmpty, "names that pretend to be Yoru")
check(ordinaryNames.filter(yoruClaimsName).isEmpty, "ordinary names")
check(YoruPluginInfo(source: "// @id demo\n// @name Yoru Tools\n// @author Someone")?.claimsYoru == true && YoruPluginInfo(source: "// @id demo\n// @name Tools\n// @author Someone")?.claimsYoru == false, "a plugin name counts too")

let photoOrigins: [(String, String?)] = [
    ("/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAkGBwgHBgkIBwgKCgkLDRYPDQwMDRsUFRAWIB0iIiAdHx8kKDQsJCYxJx8fLT0tMTU3Ojo6Iys/RD84QzQ5Ojc=", "iOS"),
    ("/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDI=", "macOS"),
    ("/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAQDAwQDAwQEAwQFBAQFBgoHBgYGBg0JCggKDw0QEA8NDw4RExgUERIXEg4PFRwVFxkZGxsbEBQdHx0aHxgaGxo=", "Desktop"),
    ("/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSg=", nil),
]
check(photoOrigins.allSatisfy { yoruPhotoOrigin(Data(base64Encoded: $0.0)!) == $0.1 }, "where a photo was sent from")
check(yoruPhotoOrigin(Data()) == nil && yoruPhotoOrigin(Data([0xff, 0xd8, 0xff, 0xe0, 0xff, 0xff])) == nil, "broken photos")

func joined(_ parts: Data...) -> Data {
    var result = Data()
    for part in parts {
        result.append(part)
    }
    return result
}
func zeros(_ count: Int) -> Data {
    return Data(repeating: 0, count: count)
}
func ascii(_ text: String) -> Data {
    return text.data(using: .isoLatin1)!
}
func oggPage(_ packets: Data...) -> Data {
    var lacing: [UInt8] = []
    var content = Data()
    for packet in packets {
        lacing.append(contentsOf: Array(repeating: UInt8(255), count: packet.count / 255))
        lacing.append(UInt8(packet.count % 255))
        content.append(packet)
    }
    return joined(ascii("OggS"), zeros(22), Data([UInt8(lacing.count)]), Data(lacing), content)
}
func opusTags(_ vendor: String) -> Data {
    return joined(ascii("OpusTags"), Data([UInt8(vendor.count), 0, 0, 0]), ascii(vendor), zeros(300))
}
let opusHead = joined(ascii("OpusHead"), zeros(11))
let twoPages = joined(oggPage(opusHead), oggPage(opusTags("libopus 1.5.1")))
check(yoruVoiceOrigin(twoPages) == "iOS" && yoruVoiceOrigin(oggPage(opusHead, opusTags("Lavf58.76.100"))) == "Desktop", "where a voice message was sent from")
check(yoruVoiceOrigin(oggPage(opusHead, opusTags("something"))) == nil && yoruVoiceOrigin(oggPage(opusTags("tweb"))) == nil && yoruVoiceOrigin(ascii("OggS")) == nil, "unknown voice messages")

func box(_ type: String, _ content: Data) -> Data {
    let size = content.count + 8
    return joined(Data([UInt8(size >> 24), UInt8((size >> 16) & 255), UInt8((size >> 8) & 255), UInt8(size & 255)]), ascii(type), content)
}
func movieTrack(_ type: String, _ name: String) -> Data {
    let code = (21 << 10) | (14 << 5) | 4
    let header = box("mdhd", joined(zeros(20), Data([UInt8(code >> 8), UInt8(code & 255), 0, 0])))
    let handler = box("hdlr", joined(zeros(8), ascii(type), zeros(12), ascii(name), zeros(1)))
    return box("trak", box("mdia", joined(header, handler)))
}
let appleMovie = joined(
    box("ftyp", joined(ascii("mp42"), Data([0, 0, 0, 1]), ascii("isommp41mp42"))),
    box("moov", joined(movieTrack("vide", "Core Media Video"), movieTrack("soun", "Core Media Audio"))),
    box("mdat", zeros(40))
)
let encoderName = box("\u{A9}too", box("data", joined(Data([0, 0, 0, 1, 0, 0, 0, 0]), ascii("Lavf60.3.100"))))
let encoderTags = box("udta", box("meta", joined(zeros(4), box("ilst", encoderName))))
let desktopMovie = joined(
    box("ftyp", joined(ascii("isom"), Data([0, 0, 2, 0]), ascii("isomiso2avc1mp41"))),
    box("moov", joined(movieTrack("vide", "VideoHandler"), movieTrack("soun", "SoundHandler"), encoderTags))
)
check(yoruRoundVideoOrigin(appleMovie) == "iOS" && yoruRoundVideoOrigin(desktopMovie) == "Desktop", "where a round video was sent from")
check(yoruRoundVideoOrigin(Data(appleMovie.dropLast(3))) == nil && yoruRoundVideoOrigin(joined(appleMovie, box("moof", Data()))) == nil && yoruRoundVideoOrigin(Data()) == nil, "unknown round videos")

let notify = YoruNotifySettings.shared
check(notify.mode == .connection && notify.keepsConnection && notify.remindsWhenClosed && notify.subscription == nil && notify.chosenToken == nil, "notifications keep the connection by default")
let pushLink = URL(string: "yoru://push?d=eyJlbmRwb2ludCI6ICJodHRwczovL3dlYi5wdXNoLmFwcGxlLmNvbS9RQWJjLV8xIiwgImtleXMiOiB7InAyNTZkaCI6ICJCQUFCQWdNRUJRWUhDQWtLQ3d3TkRnOFFFUklURkJVV0Z4Z1pHaHNjSFI0ZklDRWlJeVFsSmljb0tTb3JMQzB1THpBeE1qTTBOVFkzT0RrNk96dzlQajg9IiwgImF1dGgiOiAiQUFFQ0F3UUZCZ2NJQ1FvTERBME9EdyJ9fQ")!
let subscription = YoruWebPushSubscription(link: pushLink)
check(subscription?.endpoint == "https://web.push.apple.com/QAbc-_1" && subscription?.auth == "AAECAwQFBgcICQoLDA0ODw", "a push link")
check(YoruWebPushSubscription(link: URL(string: "yoru://push?d=eyJlbmRwb2ludCI6ICJodHRwczovL2V2aWwuZXhhbXBsZS9wdXNoLmFwcGxlLmNvbSIsICJrZXlzIjogeyJwMjU2ZGgiOiAiQkFBQkFnTUVCUVlIQ0FrS0N3d05EZzhRRVJJVEZCVVdGeGdaR2hzY0hSNGZJQ0VpSXlRbEppY29LU29yTEMwdUx6QXhNak0wTlRZM09EazZPenc5UGo4IiwgImF1dGgiOiAiQUFFQ0F3UUZCZ2NJQ1FvTERBME9EdyJ9fQ")!) == nil && YoruWebPushSubscription(link: URL(string: "yoru://push?d=AAAA")!) == nil && YoruWebPushSubscription(link: URL(string: "yoru://open?p=5")!) == nil, "foreign push links")
check(!notify.isPairing(now: 5000), "no pairing yet")
notify.beginPairing(now: 5000)
check(notify.isPairing(now: 5010) && !notify.isPairing(now: 4000) && !notify.isPairing(now: 9000), "pairing takes an hour")
notify.mode = .web
notify.setSubscription(subscription)
check(!notify.isPairing(now: 5010) && notify.chosenToken == nil && notify.keepsConnection, "no relay, so the connection stays")
remote.update(Data(remoteText.replacingOccurrences(of: "\"off\": [", with: "\"push\": \"https://push.example/\", \"off\": [").utf8), certificate: 2, now: 1000)
check(remote.pushRelay == "https://push.example" && notify.chosenToken == "{\"endpoint\":\"https://push.example/w/aHR0cHM6Ly93ZWIucHVzaC5hcHBsZS5jb20vUUFiYy1fMQ\",\"keys\":{\"auth\":\"AAECAwQFBgcICQoLDA0ODw\",\"p256dh\":\"BAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4fICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8\"}}" && !notify.keepsConnection, "a push token")
notify.setRejected(notify.chosenToken)
check(notify.isRejected && notify.keepsConnection, "a rejected token brings the connection back")
notify.setSubscription(subscription)
check(!notify.isRejected, "a new subscription is not rejected")
notify.mode = .bark
check(notify.chosenToken == nil && notify.keepsConnection, "Bark is not connected yet")
check(YoruBarkAddress(text: "http://api.day.app/abcdefgh") == nil && YoruBarkAddress(text: "https://api.day.app/") == nil && YoruBarkAddress(text: "https://api.day.app/a b") == nil && YoruBarkAddress(text: "hello") == nil && YoruBarkAddress(text: "https://api.day.app/short") == nil, "wrong Bark addresses")
let bark = YoruBarkAddress(text: " https://api.day.app/AbCdEf1234/Push%20Title/Text\n")
check(bark?.text == "https://api.day.app/AbCdEf1234" && YoruBarkAddress(text: "https://my.server:8443/AbCdEf1234")?.text == "https://my.server:8443/AbCdEf1234", "Bark addresses")
check(bark?.link(title: "Yoru", text: "a/b ?") == "https://api.day.app/AbCdEf1234/Yoru/a%2Fb%20%3F?group=Yoru&id=yoru&isArchive=0&url=yoru%3A%2F%2Fopen", "a Bark link")
notify.setBark(bark, lang: "ru")
let barkToken = (try? JSONSerialization.jsonObject(with: Data((notify.chosenToken ?? "").utf8))) as? [String: Any]
check(notify.bark == bark && (barkToken?["endpoint"] as? String)?.hasPrefix("https://api.day.app/AbCdEf1234/Yoru/%D0%9D") == true && ((barkToken?["keys"] as? [String: String])?["p256dh"] ?? "").count == 87 && !notify.keepsConnection, "a Bark token")
check(notify.chosenToken == notify.chosenToken && notify.subscription == subscription, "the token does not change by itself")
notify.setBark(nil, lang: "ru")
check(notify.chosenToken == nil && notify.keepsConnection, "Bark is disconnected")
notify.mode = .system
check(!notify.keepsConnection && notify.chosenToken == nil, "regular notifications only")
let chatLink = YoruChatLink(link: URL(string: "yoru://open?u=5&c=77&m=12&t=3")!)
check(chatLink?.accountId == 5 && chatLink?.peer == .channel(77) && chatLink?.messageId == 12 && chatLink?.threadId == 3 && YoruChatLink(link: URL(string: "yoru://open?p=-4")!)?.peer == nil && YoruChatLink(link: pushLink) == nil, "chat links")

check(yoruTextMatches(["Стикеры и эмодзи"], query: "EMOJI") && yoruTextMatches(["Stickers and Emoji"], query: "эмодзи") && yoruTextMatches(["Чаты"], query: "чат") && !yoruTextMatches(["Чаты"], query: "emoji"), "settings search in both languages")

yoruResetSettings()
check(YoruFlag.keepOneTimeMedia.isOn && !YoruFlag.pinnedReactionsInChannels.isOn && !YoruGhostSettings.shared.isGhostModeActive, "reset returns the defaults")
check(YoruRemote.shared.badge(id: 34) != nil && YoruRemote.shared.certificate == 2, "reset keeps the remote settings")
check(notify.mode == .connection && notify.subscription == subscription, "reset keeps the push subscription")

print(failures == 0 ? "All checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
