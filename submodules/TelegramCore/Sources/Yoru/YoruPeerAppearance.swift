import Foundation
import Postbox
import YoruSettings

public func yoruAllowsRestricted() -> Bool {
    return !YoruFlag.keepRestrictions.isOn
}

func yoruKeepsOneTimeMedia(_ message: Message) -> Bool {
    if !YoruFlag.keepOneTimeMedia.isOn || !message.flags.contains(.Incoming) || message.id.peerId.namespace == Namespaces.Peer.SecretChat || !message.containsSecretMedia {
        return false
    }
    return message.attributes.contains(where: { $0 is AutoclearTimeoutMessageAttribute })
}

private func yoruIsRestricted(transaction: Transaction, message: Message) -> Bool {
    if message.flags.contains(.CopyProtected) {
        return true
    } else if let group = message.peers[message.id.peerId] as? TelegramGroup {
        return group.flags.contains(.copyProtectionEnabled)
    } else if let channel = message.peers[message.id.peerId] as? TelegramChannel {
        return channel.flags.contains(.copyProtectionEnabled)
    } else if let cachedData = transaction.getPeerCachedData(peerId: message.id.peerId) as? CachedUserData {
        return cachedData.flags.contains(.copyProtectionEnabled) || cachedData.flags.contains(.myCopyProtectionEnabled)
    }
    return false
}

private func yoruLocalResource(mediaBox: MediaBox, resource: MediaResource) -> LocalFileReferenceMediaResource? {
    guard let path = mediaBox.completedResourcePath(resource) else {
        return nil
    }
    let randomId = Int64.random(in: Int64.min ... Int64.max)
    let target = NSTemporaryDirectory() + "yoru-\(randomId)"
    guard (try? FileManager.default.copyItem(atPath: path, toPath: target)) != nil else {
        return nil
    }
    let size = ((try? FileManager.default.attributesOfItem(atPath: target))?[.size] as? NSNumber)?.int64Value
    return LocalFileReferenceMediaResource(localFilePath: target, randomId: randomId, isUniquelyReferencedTemporaryFile: true, size: size)
}

private func yoruLocalMedia(mediaBox: MediaBox, media: Media) -> Media? {
    if let image = media as? TelegramMediaImage {
        guard let representation = largestImageRepresentation(image.representations), let resource = yoruLocalResource(mediaBox: mediaBox, resource: representation.resource) else {
            return nil
        }
        return TelegramMediaImage(imageId: MediaId(namespace: Namespaces.Media.LocalImage, id: Int64.random(in: Int64.min ... Int64.max)), representations: [TelegramMediaImageRepresentation(dimensions: representation.dimensions, resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false)], immediateThumbnailData: image.immediateThumbnailData, reference: nil, partialReference: nil, flags: [])
    } else if let file = media as? TelegramMediaFile {
        guard let resource = yoruLocalResource(mediaBox: mediaBox, resource: file.resource) else {
            return nil
        }
        return TelegramMediaFile(fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: Int64.random(in: Int64.min ... Int64.max)), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: file.immediateThumbnailData, mimeType: file.mimeType, size: resource.size, attributes: file.attributes, alternativeRepresentations: [])
    }
    return nil
}

private func yoruIsSticker(_ media: Media) -> Bool {
    guard let file = media as? TelegramMediaFile else {
        return false
    }
    return file.isSticker || file.isAnimatedSticker || file.isVideoSticker
}

public func yoruHidesPremiumStatuses() -> Bool {
    return YoruFlag.hidePremiumStatuses.isOn
}

public func yoruHidesReactions(inChatWith peer: Peer?) -> Bool {
    if let channel = peer as? TelegramChannel {
        if case .broadcast = channel.info {
            return YoruFlag.hideChannelReactions.isOn
        }
        return YoruFlag.hideGroupReactions.isOn
    } else if peer is TelegramGroup {
        return YoruFlag.hideGroupReactions.isOn
    } else if peer is TelegramUser || peer is TelegramSecretChat {
        return YoruFlag.hidePrivateReactions.isOn
    }
    return false
}

func yoruPreparedForwards(transaction: Transaction, mediaBox: MediaBox, messages: [(Bool, EnqueueMessage)]) -> [(Bool, EnqueueMessage)] {
    let hidesReplies = YoruFlag.hideReplyOnForward.isOn
    let allowsRestricted = yoruAllowsRestricted()
    return messages.map { transformed, message in
        guard case let .forward(source, threadId, _, attributes, correlationId) = message, let sourceMessage = transaction.getMessage(source), sourceMessage.media.count <= 1 else {
            return (transformed, message)
        }
        let options = attributes.first(where: { $0 is ForwardOptionsMessageAttribute }) as? ForwardOptionsMessageAttribute
        let isDeleted = sourceMessage.yoruDeletedDate != nil
        let isRestricted = !isDeleted && yoruIsRestricted(transaction: transaction, message: sourceMessage)
        let hidesReply = hidesReplies && options?.hideNames == true && sourceMessage.attributes.contains(where: { $0 is ReplyMessageAttribute })
        if !isDeleted && (isRestricted ? !allowsRestricted : !hidesReply) {
            return (transformed, message)
        }
        var media = sourceMessage.media.first
        if isDeleted, let current = media, !yoruIsSticker(current), let local = yoruLocalMedia(mediaBox: mediaBox, media: current) {
            media = local
        } else if isRestricted, let current = media, current is TelegramMediaImage || current is TelegramMediaFile {
            guard let local = yoruLocalMedia(mediaBox: mediaBox, media: current) else {
                return (transformed, message)
            }
            media = local
        }
        if let media, !(media is TelegramMediaImage || media is TelegramMediaFile || media is TelegramMediaWebpage) {
            return (transformed, message)
        }
        var updatedAttributes = attributes.filter { !($0 is ForwardOptionsMessageAttribute) }
        let hidesCaptions = options?.hideCaptions == true
        if !hidesCaptions, let entities = sourceMessage.textEntitiesAttribute {
            updatedAttributes.append(entities)
        }
        let hasContentMedia = media is TelegramMediaImage || media is TelegramMediaFile
        let text = hidesCaptions && hasContentMedia ? "" : sourceMessage.text
        let reference = media.flatMap { isRestricted || isDeleted ? AnyMediaReference.standalone(media: $0) : AnyMediaReference.message(message: MessageReference(sourceMessage), media: $0) }
        return (transformed, .message(text: text, attributes: updatedAttributes, inlineStickers: [:], mediaReference: reference, threadId: threadId, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: sourceMessage.groupingKey, correlationId: correlationId, bubbleUpEmojiOrStickersets: []))
    }
}
