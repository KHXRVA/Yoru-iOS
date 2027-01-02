import Foundation
import Postbox
import SwiftSignalKit
import YoruSettings

public let yoruDemoEnabled: Bool = {
    #if targetEnvironment(simulator)
    return CommandLine.arguments.contains("--yoru-demo")
    #else
    return false
    #endif
}()

public let yoruDemoIsDark: Bool = yoruDemoEnabled && CommandLine.arguments.contains("--yoru-demo-dark")

private let yoruDemoSeeded = Atomic<Bool>(value: false)

func yoruShouldSeedDemoAccount() -> Bool {
    return yoruDemoEnabled && !yoruDemoSeeded.swap(true)
}

func yoruSeedAddress(_ address: String) -> String {
    return yoruDemoEnabled ? "127.0.0.1" : address
}

public func yoruPrepareDemo(accountManager: AccountManager<TelegramAccountManagerTypes>) -> Signal<Void, NoError> {
    #if targetEnvironment(simulator)
    if yoruDemoEnabled {
        let logPath = "/tmp/yoru-screens/app-\(ProcessInfo.processInfo.processIdentifier).txt"
        freopen(logPath, "a", stdout)
        freopen(logPath, "a", stderr)
        setvbuf(stdout, nil, _IOLBF, 0)
        return accountManager.transaction { transaction -> Void in
            transaction.updateSharedData(SharedDataKeys.loggingSettings, { _ in
                return PreferencesEntry(LoggingSettings(logToFile: false, logToConsole: true, redactSensitiveData: true))
            })
            transaction.updateSharedData(SharedDataKeys.networkEngineSettings, { _ in
                return PreferencesEntry(NetworkEngineSettings(engine: .mtProtoKit))
            })
            if CommandLine.arguments.contains("--yoru-demo-russian") {
                transaction.updateSharedData(SharedDataKeys.localizationSettings, { _ in
                    return PreferencesEntry(LocalizationSettings(primaryComponent: LocalizationComponent(languageCode: "ru", localizedName: "Русский", localization: Localization(version: 1, entries: []), customPluralizationCode: nil), secondaryComponent: nil))
                })
            }
            if transaction.getCurrent() == nil {
                let id = transaction.createRecord([
                    .environment(AccountEnvironmentAttribute(environment: .test)),
                    .sortOrder(AccountSortOrderAttribute(order: 0))
                ])
                transaction.setCurrentId(id)
            }
        }
    }
    #endif
    return .single(Void())
}

#if targetEnvironment(simulator)
private func yoruDemoUser(_ id: Int64, _ firstName: String, _ lastName: String?, username: String?, phone: String?, isBot: Bool = false, flags: UserInfoFlags = []) -> TelegramUser {
    return TelegramUser(
        id: PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(id)),
        accessHash: .personal(id),
        firstName: firstName,
        lastName: lastName,
        username: username,
        phone: phone,
        photo: [],
        botInfo: isBot ? BotUserInfo(flags: [], inlinePlaceholder: nil) : nil,
        restrictionInfo: nil,
        flags: flags,
        emojiStatus: nil,
        usernames: [],
        storiesHidden: nil,
        nameColor: nil,
        backgroundEmojiId: nil,
        profileColor: nil,
        profileBackgroundEmojiId: nil,
        subscriberCount: nil,
        verificationIconFileId: nil
    )
}

private struct YoruDemoMessage {
    let author: Peer
    let text: String
    let attributes: [MessageAttribute]
    let media: [Media]

    init(_ author: Peer, _ text: String, attributes: [MessageAttribute] = [], media: [Media] = []) {
        self.author = author
        self.text = text
        self.attributes = attributes
        self.media = media
    }
}

private func yoruAddDemoChat(transaction: Transaction, peer: Peer, accountPeerId: PeerId, firstId: Int32, topDate: Int32, unread: Int32, messages: [YoruDemoMessage]) {
    let namespace = Namespaces.Message.Cloud
    let lastId = firstId + Int32(messages.count) - 1
    let isBroadcast: Bool
    if let channel = peer as? TelegramChannel, case .broadcast = channel.info {
        isBroadcast = true
    } else {
        isBroadcast = false
    }
    var storeMessages: [StoreMessage] = []
    for i in 0 ..< messages.count {
        let message = messages[i]
        let isIncoming = message.author.id != accountPeerId
        let entities = (message.attributes.first(where: { $0 is TextEntitiesMessageAttribute }) as? TextEntitiesMessageAttribute)?.entities
        let (tags, globalTags) = tagsForStoreMessage(incoming: isIncoming, attributes: message.attributes, media: message.media, textEntities: entities, isPinned: false)
        storeMessages.append(StoreMessage(
            id: MessageId(peerId: peer.id, namespace: namespace, id: firstId + Int32(i)),
            customStableId: nil,
            globallyUniqueId: nil,
            groupingKey: nil,
            threadId: nil,
            timestamp: topDate - Int32(messages.count - 1 - i) * 420,
            flags: isIncoming ? [.Incoming] : [],
            tags: tags,
            globalTags: globalTags,
            localTags: [],
            forwardInfo: nil,
            authorId: isBroadcast ? peer.id : message.author.id,
            text: message.text,
            attributes: message.attributes,
            media: message.media
        ))
    }
    let _ = transaction.addMessages(storeMessages, location: .UpperHistoryBlock)
    let range: ClosedRange<MessageId.Id> = 1 ... (Int32.max - 1)
    transaction.closeHistoryRange(peerId: peer.id, threadId: nil, namespace: namespace, space: .everywhere, range: range)
    for tag in MessageTags.all {
        transaction.closeHistoryRange(peerId: peer.id, threadId: nil, namespace: namespace, space: .tag(tag), range: range)
    }
    transaction.resetIncomingReadStates([peer.id: [namespace: .idBased(maxIncomingReadId: lastId - unread, maxOutgoingReadId: lastId, maxKnownId: lastId, count: unread, markedUnread: false)]])
    transaction.updatePeerChatListInclusion(peer.id, inclusion: .ifHasMessagesOrOneOf(groupId: .root, pinningIndex: nil, minTimestamp: nil))
}

func yoruSeedDemoAccount(transaction: Transaction) -> AuthorizedAccountState {
    let now = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
    let me = yoruDemoUser(1000001, "Yoru", "Demo", username: "yoru_demo", phone: "9996620001")
    let alice = yoruDemoUser(1000002, "Alice", "Moon", username: "alice_moon", phone: "9996620002", flags: [.isPremium])
    let max = yoruDemoUser(1000003, "Maximilian", "Longsurname-Withdash", username: "max_long_username_here", phone: nil, flags: [.isVerified])
    let bot = yoruDemoUser(1000004, "Weather Bot", nil, username: "weather_demo_bot", phone: nil, isBot: true)
    let group = TelegramGroup(id: PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(2000001)), title: "Night Walks", photo: [], participantCount: 3, role: .creator(rank: nil), membership: .Member, flags: [], defaultBannedRights: nil, migrationReference: nil, creationDate: now - 86400 * 30, version: 1)
    let channel = TelegramChannel(
        id: PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(3000001)),
        accessHash: .personal(3000001),
        title: "City News",
        username: "city_news_demo",
        photo: [],
        creationDate: now - 86400 * 300,
        version: 1,
        participationStatus: .member,
        info: .broadcast(TelegramChannelBroadcastInfo(flags: [])),
        flags: [],
        restrictionInfo: nil,
        adminRights: nil,
        bannedRights: nil,
        defaultBannedRights: nil,
        usernames: [],
        storiesHidden: nil,
        nameColor: nil,
        backgroundEmojiId: nil,
        profileColor: nil,
        profileBackgroundEmojiId: nil,
        emojiStatus: nil,
        approximateBoostLevel: nil,
        subscriptionUntilDate: nil,
        verificationIconFileId: nil,
        sendPaidMessageStars: nil,
        linkedMonoforumId: nil
    )
    let peers: [Peer] = [me, alice, max, bot, group, channel]
    transaction.updatePeersInternal(peers, update: { _, updated in
        return updated
    })
    transaction.replaceContactPeerIds(Set([alice.id]))
    let remote = """
    {"t": \(now), "push": "https://push.example", "bots": [], "support": "", "versions": {}, "badges": [
    {"id": "dev", "icon": "torii", "color": "E5383B", "ru": "{name} делает Yoru", "en": "{name} makes Yoru"},
    {"id": "sup", "icon": "heart", "color": "B57BFF", "ru": "{name} поддерживает Yoru", "en": "{name} supports Yoru"}],
    "people": {"dev": [\(me.id.id._internalGetInt64Value())], "sup": [\(alice.id.id._internalGetInt64Value())]},
    "news": [{"id": "demo", "os": ["ios"], "from": \(now - 60), "until": \(now + 86400), "url": "",
    "ru": {"title": "Новый канал Yoru", "text": "Там выходят обновления и плагины"}, "en": {"title": "New Yoru channel", "text": "Updates and plugins are posted there"}}],
    "off": [{"f": "links", "os": ["ios"], "min": 0, "max": 0, "until": \(now + 86400), "ru": "", "en": ""}],
    "plugins": {"ok": [], "bad": [
    {"h": "360bc668370269bff24c0c2c18665bcffaa3b022fc3bbf8bdf8064887e30ddf6", "ru": "Тормозит чаты.", "en": "Slows down chats."},
    {"h": "4ffae56c1856b11955ef996223c83e6d0ae07f6514465d63794ac9fec75e411e", "ru": "Тормозит чаты.", "en": "Slows down chats."}]}}
    """
    YoruRemote.shared.update(Data(remote.utf8), certificate: 0)
    YoruFlag.showForwardsCount.set(yoruDemoIsDark)
    YoruFlag.tapToRunWidgets.set(yoruDemoIsDark)
    transaction.updatePeerPresencesInternal(presences: [
        alice.id: TelegramUserPresence(status: .present(until: now + 86400), lastActivity: now),
        max.id: TelegramUserPresence(status: .present(until: now - 5400), lastActivity: now - 5400)
    ], merge: { _, updated in
        return updated
    })
    transaction.updatePeerCachedData(peerIds: Set([me.id, alice.id, max.id, bot.id]), update: { peerId, _ in
        let cachedData = CachedUserData()
            .withUpdatedPeerStatusSettings(PeerStatusSettings())
            .withUpdatedBusinessIntro(nil)
            .withUpdatedPersonalChannel(nil)
        return peerId == alice.id ? cachedData.withUpdatedAbout("Night walks, maps and long bridges") : cachedData
    })
    transaction.updatePeerCachedData(peerIds: Set([group.id]), update: { _, _ in
        return CachedGroupData().withUpdatedPeerStatusSettings(PeerStatusSettings())
    })
    transaction.updatePeerCachedData(peerIds: Set([channel.id]), update: { _, _ in
        return CachedChannelData().withUpdatedPeerStatusSettings(PeerStatusSettings()).withUpdatedAbout("Everything that happens in the city")
    })
    if let hole = telegramPostboxSeedConfiguration.initializeChatListWithHole.topLevel {
        transaction.replaceChatListHole(groupId: .root, index: hole.index, hole: nil)
    }
    if let hole = telegramPostboxSeedConfiguration.initializeChatListWithHole.groups {
        transaction.replaceChatListHole(groupId: Namespaces.PeerGroup.archive, index: hole.index, hole: nil)
    }
    transaction.setPeerChatState(channel.id, state: ChannelState(pts: 1, invalidatedPts: nil, synchronizedUntilMessageId: 3))
    initializedAppSettingsAfterLogin(transaction: transaction, appVersion: "1.0", syncContacts: false)

    let voice = TelegramMediaFile(
        fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: 5000001),
        partialReference: nil,
        resource: LocalFileMediaResource(fileId: 5000001, size: 48000),
        previewRepresentations: [],
        videoThumbnails: [],
        immediateThumbnailData: nil,
        mimeType: "audio/ogg",
        size: 48000,
        attributes: [.Audio(isVoice: true, duration: 12, title: nil, performer: nil, waveform: Data((0 ..< 63).map { UInt8(($0 * 37) % 251) }))],
        alternativeRepresentations: []
    )
    let document = TelegramMediaFile(
        fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: 5000002),
        partialReference: nil,
        resource: LocalFileMediaResource(fileId: 5000002, size: 2400000),
        previewRepresentations: [],
        videoThumbnails: [],
        immediateThumbnailData: nil,
        mimeType: "application/pdf",
        size: 2400000,
        attributes: [.FileName(fileName: "Route map with a very long file name for the night walk.pdf")],
        alternativeRepresentations: []
    )
    let linkText = "Look at this https://x.com/yoru/status/1234567890"
    let link = TextEntitiesMessageAttribute(entities: [MessageTextEntity(range: 13 ..< linkText.count, type: .Url)])

    yoruAddDemoChat(transaction: transaction, peer: alice, accountPeerId: me.id, firstId: 101, topDate: now - 60, unread: 0, messages: [
        YoruDemoMessage(alice, "Hi! Are we still going for a walk tonight?"),
        YoruDemoMessage(me, "Yes, at nine near the bridge"),
        YoruDemoMessage(alice, linkText, attributes: [link]),
        YoruDemoMessage(alice, "", media: [document]),
        YoruDemoMessage(alice, "", media: [voice]),
        YoruDemoMessage(alice, "This one was deleted by its author, but it is still here", attributes: [YoruDeletedMessageAttribute(date: now - 300)]),
        YoruDemoMessage(alice, "Let us meet at ten instead", attributes: [
            EditedMessageAttribute(date: now - 200, isHidden: false),
            YoruEditHistoryMessageAttribute(entries: [
                YoruEditHistoryMessageAttribute.Entry(date: now - 900, text: "Let us meet at half past nine", entities: []),
                YoruEditHistoryMessageAttribute.Entry(date: now - 500, text: "Let us meet at a quarter to ten", entities: [])
            ])
        ]),
        YoruDemoMessage(me, "Alright, see you there")
    ])
    yoruAddDemoChat(transaction: transaction, peer: max, accountPeerId: me.id, firstId: 201, topDate: now - 3600, unread: 2, messages: [
        YoruDemoMessage(me, "Did you get the tickets?"),
        YoruDemoMessage(max, "Not yet"),
        YoruDemoMessage(max, "I will write to you as soon as they are here, this usually takes a couple of days")
    ])
    yoruAddDemoChat(transaction: transaction, peer: group, accountPeerId: me.id, firstId: 301, topDate: now - 7200, unread: 3, messages: [
        YoruDemoMessage(me, "Who is in for Saturday?"),
        YoruDemoMessage(alice, "Me"),
        YoruDemoMessage(max, "Deleted message in a group", attributes: [YoruDeletedMessageAttribute(date: now - 7000)]),
        YoruDemoMessage(max, "I am in as well, and I can bring a thermos, two torches and a map of the old town")
    ])
    yoruAddDemoChat(transaction: transaction, peer: channel, accountPeerId: me.id, firstId: 1, topDate: now - 10800, unread: 1, messages: [
        YoruDemoMessage(channel, "The bridge is closed until Monday", attributes: [ViewCountMessageAttribute(count: 1200)]),
        YoruDemoMessage(channel, "A post that was removed from the channel", attributes: [ViewCountMessageAttribute(count: 900), YoruDeletedMessageAttribute(date: now - 9000)]),
        YoruDemoMessage(channel, "The museum works until midnight on Saturday. Entrance is free, but you have to sign up in advance.", attributes: [ViewCountMessageAttribute(count: 15400), ForwardCountMessageAttribute(count: 67)])
    ])
    yoruAddDemoChat(transaction: transaction, peer: bot, accountPeerId: me.id, firstId: 401, topDate: now - 90000, unread: 0, messages: [
        YoruDemoMessage(me, "/start"),
        YoruDemoMessage(bot, "", media: [TelegramMediaWidget(html: "<body><b>-3°</b> light wind</body>", width: 260, height: 90)].compactMap { $0 }),
        YoruDemoMessage(bot, "Clear sky, -3°, light wind")
    ])
    yoruAddDemoChat(transaction: transaction, peer: me, accountPeerId: me.id, firstId: 501, topDate: now - 180000, unread: 0, messages: [
        YoruDemoMessage(me, "Buy new batteries"),
        YoruDemoMessage(me, linkText, attributes: [link])
    ])
    return AuthorizedAccountState(isTestingEnvironment: true, masterDatacenterId: 2, peerId: me.id, state: AuthorizedAccountState.State(pts: 1, qts: 1, date: now, seq: 1), invalidatedChannels: [])
}
#endif
