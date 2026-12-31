import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import LocalizedPeerData
import TelegramPresentationData
import AccountContext
import WallpaperBackgroundNode
import YoruSettings

private let yoruShotAvatarInset: CGFloat = 38.0

private let yoruShotGradients: [(UInt32, UInt32)] = [
    (0x8e2de2, 0xe100ff),
    (0x2193b0, 0x6dd5ed),
    (0xff512f, 0xf09819),
    (0x11998e, 0x38ef7d),
    (0x0f2027, 0x2c5364),
    (0xee9ca7, 0xffdde1),
]

final class YoruShotView: UIView {
    private let context: AccountContext
    private let messages: [EngineMessage]
    private let items: [YoruShotItem]
    private let presentationData: PresentationData
    private let settings = YoruShotSettings.shared

    private var backgroundNode: WallpaperBackgroundNode?
    private var containerNode: ASDisplayNode?
    private var imageView: UIImageView?

    init(context: AccountContext, messages: [EngineMessage], items: [YoruShotItem], presentationData: PresentationData) {
        self.context = context
        self.messages = messages
        self.items = items
        self.presentationData = presentationData
        super.init(frame: CGRect())
        self.clipsToBounds = true
        self.isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    func reload(width: CGFloat) -> CGSize {
        self.containerNode?.view.removeFromSuperview()
        self.containerNode = nil
        self.imageView?.removeFromSuperview()
        self.imageView = nil

        let wallpaper = self.wallpaper()
        let backgroundNode: WallpaperBackgroundNode
        if let current = self.backgroundNode {
            backgroundNode = current
        } else {
            backgroundNode = createWallpaperBackgroundNode(context: self.context, forChatDisplay: false)
            backgroundNode.displaysAsynchronously = false
            self.backgroundNode = backgroundNode
            self.insertSubview(backgroundNode.view, at: 0)
        }
        backgroundNode.update(wallpaper: wallpaper, animated: false)
        backgroundNode.updateBubbleTheme(bubbleTheme: self.presentationData.theme, bubbleCorners: self.presentationData.chatBubbleCorners)

        let size: CGSize
        if self.settings.value(.style) == 0 {
            size = self.reloadMessages(width: width, wallpaper: wallpaper, backgroundNode: backgroundNode)
        } else {
            let padding: CGFloat = 20.0
            let image = YoruShotRenderer(items: self.items, isDark: self.presentationData.theme.overallDarkAppearance, width: width - padding * 2.0).image()
            let imageView = UIImageView(image: image)
            imageView.frame = CGRect(origin: CGPoint(x: padding, y: padding), size: image.size)
            self.addSubview(imageView)
            self.imageView = imageView
            size = CGSize(width: width, height: ceil(image.size.height + padding * 2.0))
        }
        backgroundNode.frame = CGRect(origin: CGPoint(), size: size)
        backgroundNode.updateLayout(size: size, displayMode: .aspectFill, transition: .immediate)
        return size
    }

    func image() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        format.opaque = true
        return UIGraphicsImageRenderer(size: self.bounds.size, format: format).image { _ in
            self.drawHierarchy(in: self.bounds, afterScreenUpdates: true)
        }
    }

    private func wallpaper() -> TelegramWallpaper {
        let index = self.settings.value(.background)
        if index >= 1 && index <= yoruShotGradients.count {
            let colors = yoruShotGradients[index - 1]
            return .gradient(TelegramWallpaper.Gradient(id: nil, colors: [colors.0, colors.1], settings: WallpaperSettings()))
        }
        return self.presentationData.chatWallpaper
    }

    private func reloadMessages(width: CGFloat, wallpaper: TelegramWallpaper, backgroundNode: WallpaperBackgroundNode) -> CGSize {
        let presentationData = self.presentationData
        let theme = presentationData.theme
        let hidesAvatars = self.settings.value(.avatars) == 3
        let groups = self.messageGroups()
        let items: [ListViewItem] = groups.map { messages in
            return self.context.sharedContext.makeChatMessagePreviewItem(context: self.context, messages: messages, theme: theme, strings: presentationData.strings, wallpaper: wallpaper, fontSize: presentationData.chatFontSize, chatBubbleCorners: presentationData.chatBubbleCorners, dateTimeFormat: presentationData.dateTimeFormat, nameOrder: presentationData.nameDisplayOrder, forcedResourceStatus: nil, tapMessage: nil, clickThroughMessage: nil, backgroundNode: backgroundNode, availableReactions: nil, accountPeer: nil, isCentered: false, isPreview: true, isStandalone: false, rank: nil, rankRole: nil, isGiftMessageComposerPreview: false, activateGiftMessageInput: nil)
        }

        let containerNode = ASDisplayNode()
        containerNode.subnodeTransform = CATransform3DMakeRotation(CGFloat.pi, 0.0, 0.0, 1.0)

        let params = ListViewItemLayoutParams(width: width, leftInset: 0.0, rightInset: 0.0, availableHeight: 844.0)
        var nodes: [ListViewItemNode] = []
        for i in 0 ..< items.count {
            let neighbors = ListViewItemNeighbors(previous: i == 0 ? nil : items[i - 1].neighborDescriptor, next: i == items.count - 1 ? nil : items[i + 1].neighborDescriptor)
            items[i].nodeConfiguredForParams(async: { $0() }, params: params, synchronousLoads: true, neighbors: neighbors, completion: { node, apply in
                nodes.append(node)
                apply().1(ListViewItemApply())
            })
        }

        let margin: CGFloat = 8.0
        let size = CGSize(width: width, height: ceil(nodes.reduce(margin * 2.0, { $0 + $1.frame.height })))
        containerNode.frame = CGRect(origin: CGPoint(x: hidesAvatars ? -yoruShotAvatarInset : 0.0, y: 0.0), size: size)

        var offset = margin
        for (index, node) in nodes.enumerated() {
            node.isUserInteractionEnabled = false
            containerNode.addSubnode(node)
            node.updateFrame(CGRect(origin: CGPoint(x: 0.0, y: offset), size: node.frame.size), within: size)
            if !hidesAvatars, index < groups.count, let message = groups[index].first, let author = message.author {
                let isLastOfRun = index == 0 || groups[index - 1].first?.author?.id != author.id
                if isLastOfRun {
                    let headerItem = self.context.sharedContext.makeChatMessageAvatarHeaderItem(context: self.context, timestamp: message.timestamp, peer: self.avatarPeer(author), message: message, theme: theme, strings: presentationData.strings, wallpaper: wallpaper, fontSize: presentationData.chatFontSize, chatBubbleCorners: presentationData.chatBubbleCorners, dateTimeFormat: presentationData.dateTimeFormat, nameOrder: presentationData.nameDisplayOrder)
                    let headerNode = headerItem.node(synchronousLoad: true)
                    containerNode.addSubnode(headerNode)
                    headerNode.frame = CGRect(origin: CGPoint(x: 0.0, y: offset + 3.0), size: CGSize(width: width, height: headerItem.height))
                    headerNode.updateLayout(size: headerNode.frame.size, leftInset: 0.0, rightInset: 0.0, transition: .immediate)
                }
            }
            offset += node.frame.height
        }

        self.addSubview(containerNode.view)
        self.containerNode = containerNode
        return size
    }

    private func messageGroups() -> [[EngineMessage]] {
        let groupId = EnginePeer.Id(namespace: Namespaces.Peer.CloudGroup, id: EnginePeer.Id.Id._internalFromInt64Value(1))
        var result: [[EngineMessage]] = []
        var previousKey: Int64?
        for (index, message) in self.messages.enumerated() {
            let rawMessage = message._asMessage()
            let author = message.author.map { self.shownAuthor($0) }
            var peers = rawMessage.peers
            if let author {
                peers[author.id] = author
            }
            let attributes = rawMessage.attributes.filter { !($0 is ReactionsMessageAttribute) }
            let shownMessage = EngineMessage(rawMessage.withUpdatedId(id: EngineMessage.Id(peerId: groupId, namespace: Namespaces.Message.Cloud, id: message.id.id)).withUpdatedStableId(stableId: UInt32(index + 1)).withUpdatedFlags([.Incoming]).withUpdatedAuthor(author).withUpdatedPeers(peers).withUpdatedAttributes(attributes))
            if let key = rawMessage.groupingKey, key == previousKey, !result.isEmpty {
                result[result.count - 1].append(shownMessage)
            } else {
                result.append([shownMessage])
            }
            previousKey = rawMessage.groupingKey
        }
        return result.reversed()
    }

    private func shownAuthor(_ peer: EnginePeer) -> TelegramUser {
        var name = peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
        switch self.settings.value(.names) {
        case 1:
            if let username = peer.addressName, !username.isEmpty {
                name = "@" + username
            }
        case 2:
            name = String(repeating: "\u{2588}", count: min(12, max(5, name.count)))
        default:
            break
        }
        return self.user(id: peer.id, name: name, color: peer.nameColor, emojiStatus: nil)
    }

    private func avatarPeer(_ author: EnginePeer) -> EnginePeer {
        guard let peer = self.messages.compactMap({ $0.author }).first(where: { $0.id == author.id }) else {
            return author
        }
        switch self.settings.value(.avatars) {
        case 1:
            return .user(self.user(id: peer.id, name: peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder), color: peer.nameColor, emojiStatus: nil))
        case 2:
            return .user(self.user(id: peer.id, name: " ", color: peer.nameColor, emojiStatus: nil))
        default:
            return peer
        }
    }

    private func user(id: EnginePeer.Id, name: String, color: PeerColor?, emojiStatus: PeerEmojiStatus?) -> TelegramUser {
        return TelegramUser(id: id, accessHash: nil, firstName: name, lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: emojiStatus, usernames: [], storiesHidden: nil, nameColor: color, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
    }
}
