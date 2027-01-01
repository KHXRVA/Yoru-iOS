import Foundation
import Postbox
import YoruSettings
import YoruSync

private let yoruSyncMaxVersions = 10

func yoruSyncPeerText(_ peerId: PeerId) -> String? {
    let value = peerId.id._internalGetInt64Value()
    switch peerId.namespace {
    case Namespaces.Peer.CloudUser:
        return "u\(value)"
    case Namespaces.Peer.CloudGroup:
        return "g\(value)"
    case Namespaces.Peer.CloudChannel:
        return "c\(value)"
    default:
        return nil
    }
}

func yoruSyncPeerId(_ text: String) -> PeerId? {
    guard let prefix = text.first, let value = Int64(text.dropFirst()), value > 0 else {
        return nil
    }
    let id = PeerId.Id._internalFromInt64Value(value)
    switch prefix {
    case "u":
        return PeerId(namespace: Namespaces.Peer.CloudUser, id: id)
    case "g":
        return PeerId(namespace: Namespaces.Peer.CloudGroup, id: id)
    case "c":
        return PeerId(namespace: Namespaces.Peer.CloudChannel, id: id)
    default:
        return nil
    }
}

func yoruSyncMessageId(_ key: String) -> MessageId? {
    let parts = key.components(separatedBy: ":")
    guard parts.count == 2, let peerId = yoruSyncPeerId(parts[0]), let id = Int32(parts[1]) else {
        return nil
    }
    return MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: id)
}

private func yoruSyncEntities(_ entities: [MessageTextEntity]) -> [YoruSyncEntity]? {
    let result = entities.compactMap { entity -> YoruSyncEntity? in
        var value = YoruSyncEntity(t: "", o: entity.range.lowerBound, l: entity.range.count)
        switch entity.type {
        case .Bold:
            value.t = "bold"
        case .Italic:
            value.t = "italic"
        case .Underline:
            value.t = "underline"
        case .Strikethrough:
            value.t = "strike"
        case .Spoiler:
            value.t = "spoiler"
        case .Code:
            value.t = "code"
        case let .Pre(language):
            value.t = "pre"
            value.u = language
        case let .BlockQuote(isCollapsed):
            value.t = isCollapsed ? "quoteCollapsed" : "quote"
        case .Url:
            value.t = "url"
        case let .TextUrl(url):
            value.t = "link"
            value.u = url
        case .Email:
            value.t = "email"
        case .PhoneNumber:
            value.t = "phone"
        case .Hashtag:
            value.t = "hashtag"
        case .BotCommand:
            value.t = "command"
        case .Mention:
            value.t = "mention"
        case let .TextMention(peerId):
            value.t = "user"
            value.id = "\(peerId.id._internalGetInt64Value())"
        case let .CustomEmoji(_, fileId):
            value.t = "emoji"
            value.id = "\(fileId)"
        case .BankCard:
            value.t = "card"
        default:
            return nil
        }
        return value
    }
    return result.isEmpty ? nil : result
}

private func yoruSyncMessageEntities(_ entities: [YoruSyncEntity]?, length: Int) -> [MessageTextEntity] {
    return (entities ?? []).compactMap { entity -> MessageTextEntity? in
        guard entity.o >= 0, entity.l > 0, entity.o + entity.l <= length else {
            return nil
        }
        let type: MessageTextEntityType
        switch entity.t {
        case "bold":
            type = .Bold
        case "italic":
            type = .Italic
        case "underline":
            type = .Underline
        case "strike":
            type = .Strikethrough
        case "spoiler":
            type = .Spoiler
        case "code":
            type = .Code
        case "pre":
            type = .Pre(language: entity.u)
        case "quote":
            type = .BlockQuote(isCollapsed: false)
        case "quoteCollapsed":
            type = .BlockQuote(isCollapsed: true)
        case "url":
            type = .Url
        case "link":
            type = .TextUrl(url: entity.u ?? "")
        case "email":
            type = .Email
        case "phone":
            type = .PhoneNumber
        case "hashtag", "cashtag":
            type = .Hashtag
        case "command":
            type = .BotCommand
        case "mention":
            type = .Mention
        case "user":
            guard let peerId = entity.id.flatMap({ yoruSyncPeerId("u" + $0) }) else {
                return nil
            }
            type = .TextMention(peerId: peerId)
        case "emoji":
            guard let fileId = entity.id.flatMap({ Int64($0) }) else {
                return nil
            }
            type = .CustomEmoji(stickerPack: nil, fileId: fileId)
        case "card":
            type = .BankCard
        default:
            return nil
        }
        return MessageTextEntity(range: entity.o ..< entity.o + entity.l, type: type)
    }
}

private func yoruSyncVersions(_ entries: [YoruEditHistoryMessageAttribute.Entry]) -> [YoruSyncVersion]? {
    let result = entries.suffix(yoruSyncMaxVersions).map { YoruSyncVersion(date: $0.date, text: $0.text, ent: yoruSyncEntities($0.entities)) }
    return result.isEmpty ? nil : result
}

private func yoruSyncEntries(_ versions: [YoruSyncVersion]?) -> [YoruEditHistoryMessageAttribute.Entry] {
    return (versions ?? []).map { version in
        return YoruEditHistoryMessageAttribute.Entry(date: version.date, text: version.text, entities: yoruSyncMessageEntities(version.ent, length: version.text.utf16.count))
    }
}

func yoruSyncMainMedia(_ message: Message) -> (media: Media, resource: MediaResource)? {
    for media in message.effectiveMedia {
        if let image = media as? TelegramMediaImage, let representation = largestImageRepresentation(image.representations) {
            return (image, representation.resource)
        } else if let file = media as? TelegramMediaFile {
            return (file, file.resource)
        }
    }
    return nil
}

private func yoruSyncMedia(_ message: Message) -> YoruSyncMedia? {
    guard let (media, resource) = yoruSyncMainMedia(message) else {
        return nil
    }
    if let image = media as? TelegramMediaImage {
        var result = YoruSyncMedia(kind: .photo, size: resource.size ?? 0)
        let dimensions = largestImageRepresentation(image.representations)?.dimensions
        result.w = dimensions?.width
        result.h = dimensions?.height
        result.thumb = image.immediateThumbnailData?.base64EncodedString()
        return result
    }
    guard let file = media as? TelegramMediaFile else {
        return nil
    }
    let kind: YoruSyncMedia.Kind
    if file.isInstantVideo {
        kind = .round
    } else if file.isVoice {
        kind = .voice
    } else if file.isMusic {
        kind = .audio
    } else if file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
        kind = .sticker
    } else if file.isAnimated {
        kind = .gif
    } else if file.isVideo {
        kind = .video
    } else {
        kind = .file
    }
    var result = YoruSyncMedia(kind: kind, size: file.size ?? resource.size ?? 0)
    result.mime = file.mimeType
    result.name = file.fileName
    result.w = file.dimensions?.width
    result.h = file.dimensions?.height
    result.thumb = file.immediateThumbnailData?.base64EncodedString()
    for attribute in file.attributes {
        switch attribute {
        case let .Video(duration, _, _, _, _, _, _):
            result.dur = duration
        case let .Audio(_, duration, title, performer, waveform):
            result.dur = Double(duration)
            result.title = title
            result.perf = performer
            result.wave = waveform?.base64EncodedString()
        case let .Sticker(displayText, _, _):
            result.alt = displayText
        default:
            break
        }
    }
    return result
}

private func yoruSyncStoredMedia(_ media: YoruSyncMedia) -> Media? {
    guard let kind = YoruSyncMedia.Kind(rawValue: media.kind) else {
        return nil
    }
    let fileId = Int64.random(in: Int64.min ... Int64.max)
    let resource = LocalFileMediaResource(fileId: fileId, size: media.size)
    let dimensions = PixelDimensions(width: max(1, media.w ?? 0), height: max(1, media.h ?? 0))
    let thumbnail = media.thumb.flatMap { Data(base64Encoded: $0) }
    if kind == .photo {
        return TelegramMediaImage(imageId: MediaId(namespace: Namespaces.Media.LocalImage, id: fileId), representations: [TelegramMediaImageRepresentation(dimensions: dimensions, resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false)], immediateThumbnailData: thumbnail, reference: nil, partialReference: nil, flags: [])
    }
    var attributes: [TelegramMediaFileAttribute] = []
    if let name = media.name, !name.isEmpty {
        attributes.append(.FileName(fileName: name))
    }
    let duration = media.dur ?? 0.0
    let mimeType: String
    switch kind {
    case .video, .round, .gif:
        attributes.append(.Video(duration: duration, size: dimensions, flags: kind == .round ? .instantRoundVideo : .supportsStreaming, preloadSize: nil, coverTime: nil, videoCodec: nil))
        if kind == .gif {
            attributes.append(.Animated)
        }
        mimeType = "video/mp4"
    case .voice:
        attributes.append(.Audio(isVoice: true, duration: Int(duration), title: nil, performer: nil, waveform: media.wave.flatMap { Data(base64Encoded: $0) }))
        mimeType = "audio/ogg"
    case .audio:
        attributes.append(.Audio(isVoice: false, duration: Int(duration), title: media.title, performer: media.perf, waveform: nil))
        mimeType = "audio/mpeg"
    case .sticker:
        attributes.append(.Sticker(displayText: media.alt ?? "", packReference: nil, maskData: nil))
        attributes.append(.ImageSize(size: dimensions))
        mimeType = "image/webp"
    case .photo, .file:
        mimeType = "application/octet-stream"
    }
    return TelegramMediaFile(fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: fileId), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: thumbnail, mimeType: media.mime ?? mimeType, size: media.size, attributes: attributes, alternativeRepresentations: [])
}

func yoruSyncDeletedEvent(message: Message, date: Int32, maxFileSize: Int64) -> YoruSyncEvent? {
    guard message.id.namespace == Namespaces.Message.Cloud, let chat = yoruSyncPeerText(message.id.peerId) else {
        return nil
    }
    var event = YoruSyncEvent(kind: .deleted, chat: chat, id: message.id.id)
    event.date = message.timestamp
    event.del = date
    if let author = message.author {
        event.from = yoruSyncPeerText(author.id)
        event.name = author.debugDisplayTitle
    }
    event.out = message.flags.contains(.Incoming) ? nil : true
    event.text = message.text
    event.ent = yoruSyncEntities(message.textEntitiesAttribute?.entities ?? [])
    if let reply = message.attributes.compactMap({ $0 as? ReplyMessageAttribute }).first, reply.messageId.peerId == message.id.peerId {
        event.reply = reply.messageId.id
    }
    if let forwardInfo = message.forwardInfo {
        event.fwd = (forwardInfo.source ?? forwardInfo.author)?.debugDisplayTitle ?? forwardInfo.authorSignature
    }
    event.group = message.groupingKey.flatMap { "\($0)" }
    event.topic = message.threadId.flatMap { "\($0)" }
    event.edits = yoruSyncVersions(message.yoruEditHistory)
    if var media = yoruSyncMedia(message) {
        media.has = maxFileSize > 0 && media.size <= maxFileSize
        event.media = media
    }
    return event
}

func yoruSyncEditedEvent(messageId: MessageId, entries: [YoruEditHistoryMessageAttribute.Entry]) -> YoruSyncEvent? {
    guard messageId.namespace == Namespaces.Message.Cloud, let chat = yoruSyncPeerText(messageId.peerId), let edits = yoruSyncVersions(entries) else {
        return nil
    }
    var event = YoruSyncEvent(kind: .edited, chat: chat, id: messageId.id)
    event.edits = edits
    return event
}

func yoruSyncApply(transaction: Transaction, mediaBox: MediaBox, accountPeerId: PeerId, event: YoruSyncEvent) -> Message? {
    guard let chat = event.chat, let peerId = yoruSyncPeerId(chat), let id = event.id, id > 0, peerId != accountPeerId, yoruSavingExclusion(peerId: peerId) != .never else {
        return nil
    }
    let messageId = MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: id)
    let entries = yoruSyncEntries(event.edits)
    if let message = transaction.getMessage(messageId) {
        yoruMergeVersions(transaction: transaction, message: message, entries: entries)
        if event.kind == .deleted && message.yoruDeletedDate == nil {
            yoruMarkDeleted(transaction: transaction, mediaBox: mediaBox, id: messageId, date: event.del ?? message.timestamp)
        }
        return transaction.getMessage(messageId)
    }
    guard event.kind == .deleted, let timestamp = event.date, transaction.getPeer(peerId) != nil else {
        return nil
    }
    let isOutgoing = event.out == true
    let authorId = event.from.flatMap { yoruSyncPeerId($0) }
    if let authorId, authorId.namespace == Namespaces.Peer.CloudUser, transaction.getPeer(authorId) == nil {
        let author = TelegramUser(id: authorId, accessHash: nil, firstName: event.name, lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
        transaction.updatePeersInternal([author], update: { current, updated in
            return current ?? updated
        })
    }
    let text = event.text ?? ""
    let entities = yoruSyncMessageEntities(event.ent, length: text.utf16.count)
    var attributes: [MessageAttribute] = [YoruDeletedMessageAttribute(date: event.del ?? timestamp)]
    if !entities.isEmpty {
        attributes.append(TextEntitiesMessageAttribute(entities: entities))
    }
    if let reply = event.reply {
        attributes.append(ReplyMessageAttribute(messageId: MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: reply), threadMessageId: nil, quote: nil, isQuote: false, innerSubject: nil))
    }
    if !entries.isEmpty {
        attributes.append(YoruEditHistoryMessageAttribute(entries: entries))
    }
    attributes = yoruAttributesWithCurrentState(transaction: transaction, peerId: peerId, attributes: attributes)
    let media = event.media.flatMap { yoruSyncStoredMedia($0) }.flatMap { [$0] } ?? []
    let (tags, globalTags) = tagsForStoreMessage(incoming: !isOutgoing, attributes: attributes, media: media, textEntities: entities, isPinned: false)
    let forwardInfo = event.fwd.flatMap { StoreMessageForwardInfo(authorId: nil, sourceId: nil, sourceMessageId: nil, date: timestamp, authorSignature: $0, psaType: nil, flags: []) }
    let message = StoreMessage(id: .Id(messageId), customStableId: nil, globallyUniqueId: nil, groupingKey: event.group.flatMap { Int64($0) }, threadId: event.topic.flatMap { Int64($0) }, timestamp: timestamp, flags: [], tags: tags, globalTags: globalTags, localTags: [], forwardInfo: forwardInfo, authorId: authorId, text: text, attributes: attributes, media: media)
    let _ = transaction.addMessages([message], location: .Random)
    if !isOutgoing {
        transaction.updateMessage(messageId, update: { _ in
            return .update(message.withUpdatedFlags([.Incoming]))
        })
    }
    return transaction.getMessage(messageId)
}

private func yoruMergeVersions(transaction: Transaction, message: Message, entries: [YoruEditHistoryMessageAttribute.Entry]) {
    let current = message.yoruEditHistory
    let added = entries.filter { entry in
        return !current.contains(where: { $0.date == entry.date && $0.text == entry.text }) && entry.text != message.text
    }
    if added.isEmpty {
        return
    }
    let merged = (current + added).sorted(by: { $0.date < $1.date })
    transaction.updateMessage(message.id, update: { currentMessage in
        let attributes = currentMessage.attributes.filter { !($0 is YoruEditHistoryMessageAttribute) } + [YoruEditHistoryMessageAttribute(entries: merged)]
        return .update(StoreMessage(id: currentMessage.id, customStableId: nil, globallyUniqueId: currentMessage.globallyUniqueId, groupingKey: currentMessage.groupingKey, threadId: currentMessage.threadId, timestamp: currentMessage.timestamp, flags: StoreMessageFlags(currentMessage.flags), tags: currentMessage.tags, globalTags: currentMessage.globalTags, localTags: currentMessage.localTags, forwardInfo: currentMessage.forwardInfo.flatMap(StoreMessageForwardInfo.init), authorId: currentMessage.author?.id, text: currentMessage.text, attributes: attributes, media: currentMessage.media))
    })
}
