import Foundation
import UIKit
import Display
import AppBundle
import TelegramCore
import LocalizedPeerData
import AccountContext
import UndoUI
import YoruSettings

private let yoruBadgeIcons: [String: String] = [
    "heart": "YoruBadgeHeart",
    "star": "YoruBadgeStar",
    "moon": "YoruBadgeMoon",
    "bug": "YoruBadgeBug",
    "crown": "YoruBadgeCrown",
]

private func yoruBadge(_ peer: EnginePeer) -> YoruRemote.Badge? {
    return yoruPeerIdText(peer).flatMap { Int64($0) }.flatMap { YoruRemote.shared.badge(id: $0) }
}

public func yoruHasBadge(_ peer: EnginePeer) -> Bool {
    return yoruBadge(peer) != nil
}

private var yoruBadgeImages: [String: UIImage] = [:]

public func yoruBadgeImage(_ peer: EnginePeer) -> UIImage? {
    guard let badge = yoruBadge(peer) else {
        return nil
    }
    let key = "\(badge.icon) \(badge.color)"
    if let image = yoruBadgeImages[key] {
        return image
    }
    guard let seal = generateTintedImage(image: UIImage(bundleImageName: "YoruBadgeSeal"), color: UIColor(rgb: badge.color)), let icon = UIImage(bundleImageName: yoruBadgeIcons[badge.icon] ?? "YoruBadgeTorii") else {
        return nil
    }
    let image = UIGraphicsImageRenderer(size: seal.size).image { _ in
        let rect = CGRect(origin: CGPoint(), size: seal.size)
        seal.draw(in: rect)
        icon.draw(in: rect)
    }
    yoruBadgeImages[key] = image
    return image
}

public func yoruShowBadge(context: AccountContext, peer: EnginePeer) {
    guard let badge = yoruBadge(peer) else {
        return
    }
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let name = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
    let text = badge.text(presentationData.strings.baseLanguageCode).replacingOccurrences(of: "{name}", with: name)
    context.sharedContext.presentGlobalController(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: 3.0, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), nil)
}
