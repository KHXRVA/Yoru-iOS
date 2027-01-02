import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import LocalizedPeerData
import TelegramPresentationData
import AccountContext
import AvatarNode
import EmojiStatusComponent
import YoruSettings

private let yoruAuthorColors: [UInt32] = [0xe15052, 0xe0802b, 0xa05ff3, 0x27a910, 0x27acce, 0x3391d4, 0xdd4371]

public func yoruPresentMessageShot(context: AccountContext, messageIds: [EngineMessage.Id], theme: PresentationTheme, wallpaper: TelegramWallpaper, from controller: UIViewController) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }.withUpdated(theme: theme).withUpdated(chatWallpaper: wallpaper)
    let lang = presentationData.strings.baseLanguageCode
    if let offText = YoruRemote.shared.offText(.shots, lang: lang) {
        let alert = UIAlertController(title: nil, message: offText, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: presentationData.strings.Common_OK, style: .default))
        controller.present(alert, animated: true)
        return
    }
    let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Messages.Messages(ids: Set(messageIds)))
    |> mapToSignal { messages -> Signal<([EngineMessage], [EnginePeer.Id: UIImage]), NoError> in
        let sorted = messages.values.sorted(by: { $0.index < $1.index })
        var peers: [EnginePeer.Id: EnginePeer] = [:]
        for message in sorted {
            if let author = message.author {
                peers[author.id] = author
            }
        }
        if peers.isEmpty {
            return .single((sorted, [:]))
        }
        let avatars = peers.values.map { peer -> Signal<(EnginePeer.Id, UIImage?), NoError> in
            return peerAvatarCompleteImage(account: context.account, peer: peer, size: CGSize(width: 40.0, height: 40.0))
            |> take(1)
            |> timeout(3.0, queue: .mainQueue(), alternate: .single(nil))
            |> map { image -> (EnginePeer.Id, UIImage?) in
                return (peer.id, image)
            }
        }
        return combineLatest(avatars)
        |> map { values -> ([EngineMessage], [EnginePeer.Id: UIImage]) in
            var images: [EnginePeer.Id: UIImage] = [:]
            for (id, image) in values {
                images[id] = image
            }
            return (sorted, images)
        }
    }
    |> take(1)
    |> deliverOnMainQueue).start(next: { [weak controller] messages, avatars in
        guard let controller, !messages.isEmpty else {
            return
        }
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        let items = messages.map { message -> YoruShotItem in
            let author = message.author
            let authorValue = author?.id.id._internalGetInt64Value() ?? 0
            var image: UIImage?
            var mediaTitle: String?
            for media in message.media {
                if let photo = media as? TelegramMediaImage {
                    if let representation = largestImageRepresentation(photo.representations), let path = context.engine.resources.completedResourcePath(id: EngineMediaResource.Id(representation.resource.id)) {
                        image = UIImage(contentsOfFile: path)
                    }
                    mediaTitle = yoruText("media.photo", lang)
                } else if let file = media as? TelegramMediaFile {
                    let key: String
                    if file.isInstantVideo {
                        key = "media.round"
                    } else if file.isVoice {
                        key = "media.voice"
                    } else if file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
                        key = "media.sticker"
                    } else if file.isAnimated {
                        key = "media.gif"
                    } else if file.isVideo {
                        key = "media.video"
                    } else {
                        key = "media.file"
                    }
                    mediaTitle = yoruText(key, lang)
                    if let fileName = file.fileName, key == "media.file" {
                        mediaTitle = fileName
                    }
                    if let representation = largestImageRepresentation(file.previewRepresentations), let path = context.engine.resources.completedResourcePath(id: EngineMediaResource.Id(representation.resource.id)) {
                        image = UIImage(contentsOfFile: path)
                    }
                }
            }
            let entities = (message.attributes.first(where: { $0 is TextEntitiesMessageAttribute }) as? TextEntitiesMessageAttribute)?.entities ?? []
            let nameColor = yoruAuthorNameColor(context: context, peer: author, isDark: presentationData.theme.overallDarkAppearance)
            return YoruShotItem(
                authorId: authorValue,
                name: author?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? "",
                username: author?.addressName,
                avatar: author.flatMap { avatars[$0.id] },
                color: UIColor(rgb: yoruAuthorColors[Int(abs(authorValue) % Int64(yoruAuthorColors.count))]),
                nameColor: nameColor,
                status: yoruAuthorStatus(peer: author, color: nameColor, theme: presentationData.theme),
                text: message.text,
                entities: entities,
                image: image,
                mediaTitle: mediaTitle,
                date: formatter.string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))
            )
        }
        let isDark = presentationData.theme.overallDarkAppearance
        let shotView = YoruShotView(context: context, messages: messages, items: items, presentationData: presentationData)
        let navigationController = UINavigationController(rootViewController: YoruShotController(shotView: shotView, lang: lang))
        navigationController.overrideUserInterfaceStyle = isDark ? .dark : .light
        controller.present(navigationController, animated: true)
    })
}

private func yoruAuthorNameColor(context: AccountContext, peer: EnginePeer?, isDark: Bool) -> UIColor {
    switch peer?.nameColor {
    case let .preset(color):
        return context.peerNameColors.get(color, dark: isDark).main
    case let .collectible(color):
        return color.peerNameColors(dark: isDark).main
    default:
        return context.peerNameColors.get(.blue, dark: isDark).main
    }
}

private func yoruAuthorStatus(peer: EnginePeer?, color: UIColor, theme: PresentationTheme) -> YoruShotStatus? {
    guard let peer else {
        return nil
    }
    if let emojiStatus = peer.emojiStatus {
        return YoruShotStatus(
            content: .animation(content: .customEmoji(fileId: emojiStatus.fileId), size: yoruShotStatusSize, placeholderColor: theme.list.mediaPlaceholderColor, themeColor: color.withMultipliedAlpha(0.4), loopMode: .count(2)),
            particleColor: emojiStatus.color.flatMap { UIColor(rgb: UInt32(bitPattern: $0)) }
        )
    }
    if peer.isVerified {
        return YoruShotStatus(content: .verified(fillColor: theme.list.itemCheckColors.fillColor, foregroundColor: theme.list.itemCheckColors.foregroundColor, sizeType: .compact), particleColor: nil)
    }
    if peer.isPremium && !yoruHidesPremiumStatuses() {
        return YoruShotStatus(content: .premium(color: color.withMultipliedAlpha(0.4)), particleColor: nil)
    }
    return nil
}

private final class YoruShotController: UIViewController {
    private let shotView: YoruShotView
    private let lang: String
    private let scrollView = UIScrollView()
    private let clippingView = UIView()
    private var shownWidth: CGFloat?

    init(shotView: YoruShotView, lang: String) {
        self.shotView = shotView
        self.lang = lang
        super.init(nibName: nil, bundle: nil)
        self.title = yoruText("shot", lang)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemGroupedBackground
        self.scrollView.alwaysBounceVertical = true
        self.view.addSubview(self.scrollView)
        self.clippingView.layer.cornerRadius = 16.0
        self.clippingView.clipsToBounds = true
        self.scrollView.addSubview(self.clippingView)
        self.clippingView.addSubview(self.shotView)
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.donePressed))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .action, target: self, action: #selector(self.sharePressed))
        self.navigationController?.setToolbarHidden(false, animated: false)
        self.updateToolbar()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.scrollView.frame = self.view.bounds
        let width = floor(min(self.view.bounds.width - 16.0, 480.0))
        if width > 0.0 && self.shownWidth != width {
            self.shownWidth = width
            self.reload()
        }
    }

    private func reload() {
        guard let width = self.shownWidth else {
            return
        }
        let size = self.shotView.reload(width: width)
        self.shotView.frame = CGRect(origin: CGPoint(), size: size)
        self.clippingView.frame = CGRect(origin: CGPoint(x: floor((self.view.bounds.width - size.width) / 2.0), y: 16.0), size: size)
        self.scrollView.contentSize = CGSize(width: self.view.bounds.width, height: size.height + 32.0)
    }

    private func updateToolbar() {
        let flexible = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let buttons = [
            self.option(.style, icon: "rectangle.3.group", titles: ["shot.style.0", "shot.style.1", "shot.style.2"]),
            self.option(.background, icon: "paintpalette", titles: (0 ... 6).map { "shot.background.\($0)" }),
            self.option(.avatars, icon: "person.crop.circle", titles: (0 ... 3).map { "shot.avatars.\($0)" }),
            self.option(.names, icon: "textformat", titles: (0 ... 2).map { "shot.names.\($0)" }),
            self.option(.hideDate, icon: "clock", titles: ["shot.date.0", "shot.date.1"]),
        ]
        var items: [UIBarButtonItem] = []
        for button in buttons {
            if !items.isEmpty {
                items.append(flexible)
            }
            items.append(button)
        }
        self.toolbarItems = items
    }

    private func option(_ key: YoruShotSettings.Key, icon: String, titles: [String]) -> UIBarButtonItem {
        let current = YoruShotSettings.shared.value(key)
        let actions = titles.enumerated().map { index, title in
            return UIAction(title: yoruText(title, self.lang), state: index == current ? .on : .off, handler: { [weak self] _ in
                YoruShotSettings.shared.set(index, key)
                self?.updateToolbar()
                self?.reload()
            })
        }
        let item = UIBarButtonItem(title: nil, image: UIImage(systemName: icon), primaryAction: nil, menu: UIMenu(children: actions))
        item.accessibilityLabel = yoruText("shot.\(key.rawValue)", self.lang)
        return item
    }

    @objc private func donePressed() {
        self.dismiss(animated: true)
    }

    @objc private func sharePressed() {
        let controller = UIActivityViewController(activityItems: [self.shotView.image()], applicationActivities: nil)
        controller.popoverPresentationController?.barButtonItem = self.navigationItem.rightBarButtonItem
        self.present(controller, animated: true)
    }
}
