import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import LocalizedPeerData
import TelegramPresentationData
import AccountContext
import AvatarNode
import YoruSettings

private let yoruAuthorColors: [UInt32] = [0xe15052, 0xe0802b, 0xa05ff3, 0x27a910, 0x27acce, 0x3391d4, 0xdd4371]

public func yoruPresentMessageShot(context: AccountContext, messageIds: [EngineMessage.Id], from controller: UIViewController) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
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
            return YoruShotItem(
                authorId: authorValue,
                name: author?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? "",
                username: author?.addressName,
                avatar: author.flatMap { avatars[$0.id] },
                color: UIColor(rgb: yoruAuthorColors[Int(abs(authorValue) % Int64(yoruAuthorColors.count))]),
                isOutgoing: author?.id == context.account.peerId,
                text: message.text,
                entities: entities,
                image: image,
                mediaTitle: mediaTitle,
                date: formatter.string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))
            )
        }
        let isDark = presentationData.theme.overallDarkAppearance
        let navigationController = UINavigationController(rootViewController: YoruShotController(items: items, lang: lang, isDark: isDark))
        navigationController.overrideUserInterfaceStyle = isDark ? .dark : .light
        controller.present(navigationController, animated: true)
    })
}

private final class YoruShotController: UIViewController {
    private let items: [YoruShotItem]
    private let lang: String
    private let isDark: Bool
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private var image: UIImage?

    init(items: [YoruShotItem], lang: String, isDark: Bool) {
        self.items = items
        self.lang = lang
        self.isDark = isDark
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
        self.imageView.contentMode = .scaleAspectFit
        self.imageView.layer.cornerRadius = 16.0
        self.imageView.clipsToBounds = true
        self.scrollView.addSubview(self.imageView)
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.donePressed))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .action, target: self, action: #selector(self.sharePressed))
        self.navigationController?.setToolbarHidden(false, animated: false)
        self.reload()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.scrollView.frame = self.view.bounds
        self.updateImageFrame()
    }

    private func updateImageFrame() {
        guard let image = self.image, image.size.width > 0.0 else {
            return
        }
        let width = min(self.view.bounds.width - 32.0, 480.0)
        let height = floor(width * image.size.height / image.size.width)
        self.imageView.frame = CGRect(x: floor((self.view.bounds.width - width) / 2.0), y: 16.0, width: width, height: height)
        self.scrollView.contentSize = CGSize(width: self.view.bounds.width, height: height + 32.0)
    }

    private func reload() {
        let image = YoruShotRenderer(items: self.items, isDark: self.isDark).image()
        self.image = image
        self.imageView.image = image
        self.updateImageFrame()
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
        guard let image = self.image else {
            return
        }
        let controller = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        controller.popoverPresentationController?.barButtonItem = self.navigationItem.rightBarButtonItem
        self.present(controller, animated: true)
    }
}
