import Foundation
import UIKit
import Display
import AppBundle
import TelegramCore
import LocalizedPeerData
import AccountContext
import UndoUI
import YoruSettings

private let yoruBadgeSymbols: [String: String] = [
    "heart": "heart.fill",
    "star": "star.fill",
    "moon": "moon.fill",
    "bug": "ladybug.fill",
    "crown": "crown.fill",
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
    let color = UIColor(rgb: badge.color)
    let image: UIImage?
    if let symbol = yoruBadgeSymbols[badge.icon], let symbolImage = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17.0, weight: .semibold)) {
        image = symbolImage.withTintColor(color, renderingMode: .alwaysOriginal)
    } else {
        image = yoruToriiImage(color: color)
    }
    yoruBadgeImages[key] = image
    return image
}

private func yoruToriiImage(color: UIColor) -> UIImage? {
    guard let seal = generateTintedImage(image: UIImage(bundleImageName: "YoruBadge"), color: color), let torii = UIImage(bundleImageName: "YoruBadgeTorii") else {
        return nil
    }
    return UIGraphicsImageRenderer(size: seal.size).image { _ in
        let rect = CGRect(origin: CGPoint(), size: seal.size)
        seal.draw(in: rect)
        torii.draw(in: rect)
    }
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
