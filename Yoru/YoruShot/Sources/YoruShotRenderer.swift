import Foundation
import UIKit
import Display
import TelegramCore
import EmojiStatusComponent
import YoruSettings

let yoruShotStatusSize = CGSize(width: 20.0, height: 20.0)

struct YoruShotStatus {
    let content: EmojiStatusComponent.Content
    let particleColor: UIColor?
}

struct YoruShotStatusPlace {
    let status: YoruShotStatus
    let origin: CGPoint
}

struct YoruShotItem {
    let authorId: Int64
    let name: String
    let username: String?
    let avatar: UIImage?
    let color: UIColor
    let nameColor: UIColor
    let status: YoruShotStatus?
    let text: String
    let entities: [MessageTextEntity]
    let image: UIImage?
    let mediaTitle: String?
    let date: String
}

private func yoruColor(_ value: UInt32) -> UIColor {
    return UIColor(rgb: value)
}

final class YoruShotRenderer {
    private let items: [YoruShotItem]
    private let isDark: Bool
    private let width: CGFloat
    private let settings = YoruShotSettings.shared
    private(set) var statusPlaces: [YoruShotStatusPlace] = []

    init(items: [YoruShotItem], isDark: Bool, width: CGFloat) {
        self.items = items
        self.isDark = isDark
        self.width = width
    }

    private var textColor: UIColor {
        return self.isDark ? .white : .black
    }

    private var secondaryColor: UIColor {
        return self.isDark ? UIColor(white: 1.0, alpha: 0.5) : UIColor(white: 0.0, alpha: 0.45)
    }

    private var surfaceColor: UIColor {
        return self.isDark ? yoruColor(0x1c1c1e) : .white
    }

    func image() -> UIImage {
        self.statusPlaces = []
        let content = self.settings.value(.style) == 2 ? self.code() : self.cards()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        format.opaque = false
        return UIGraphicsImageRenderer(size: content.bounds.size, format: format).image { context in
            content.layer.render(in: context.cgContext)
        }
    }

    private func attributed(_ item: YoruShotItem, size: CGFloat, color: UIColor, link: UIColor) -> NSAttributedString {
        let result = NSMutableAttributedString(string: item.text, attributes: [.font: UIFont.systemFont(ofSize: size), .foregroundColor: color])
        for entity in item.entities {
            let lower = max(0, entity.range.lowerBound)
            let upper = min(result.length, entity.range.upperBound)
            if lower >= upper {
                continue
            }
            let range = NSRange(location: lower, length: upper - lower)
            switch entity.type {
            case .Bold:
                result.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: size), range: range)
            case .Italic:
                result.addAttribute(.font, value: UIFont.italicSystemFont(ofSize: size), range: range)
            case .Code, .Pre:
                result.addAttribute(.font, value: UIFont.monospacedSystemFont(ofSize: size - 1.0, weight: .regular), range: range)
            case .Strikethrough:
                result.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            case .Underline:
                result.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            case .Url, .TextUrl, .Mention, .TextMention, .Hashtag, .BotCommand, .Email, .PhoneNumber:
                result.addAttribute(.foregroundColor, value: link, range: range)
            default:
                break
            }
        }
        return result
    }

    private func label(_ text: NSAttributedString, width: CGFloat) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.attributedText = text
        let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        label.frame = CGRect(origin: CGPoint(), size: CGSize(width: min(width, ceil(size.width)), height: ceil(size.height)))
        return label
    }

    private func displayName(_ item: YoruShotItem) -> String {
        if self.settings.value(.names) == 1, let username = item.username {
            return "@" + username
        }
        return item.name
    }

    private func shownStatus(_ item: YoruShotItem) -> YoruShotStatus? {
        return self.settings.value(.names) == 2 ? nil : item.status
    }

    private func nameView(_ item: YoruShotItem, size: CGFloat, color: UIColor, width: CGFloat) -> UIView {
        let label = self.label(NSAttributedString(string: self.displayName(item), attributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color]), width: width)
        label.numberOfLines = 1
        label.frame.size.height = min(label.frame.height, ceil(size * 1.4))
        if self.settings.value(.names) == 2 {
            let result = UIView(frame: CGRect(origin: CGPoint(), size: CGSize(width: min(width, 140.0, max(60.0, label.frame.width)), height: label.frame.height)))
            result.addSubview(yoruShotCover(frame: result.bounds, color: color))
            return result
        }
        return label
    }

    private func avatarView(_ item: YoruShotItem, size: CGFloat) -> UIView? {
        let mode = self.settings.value(.avatars)
        if mode == 3 {
            return nil
        }
        let frame = CGRect(origin: CGPoint(), size: CGSize(width: size, height: size))
        if mode == 0, let avatar = item.avatar {
            let view = UIImageView(image: avatar)
            view.frame = frame
            view.layer.cornerRadius = size / 2.0
            view.clipsToBounds = true
            return view
        }
        let view = UIView(frame: frame)
        view.backgroundColor = item.color
        view.layer.cornerRadius = size / 2.0
        view.clipsToBounds = true
        if mode != 2 {
            let letters = item.name.split(separator: " ").prefix(2).compactMap { $0.first }.map { String($0) }.joined().uppercased()
            let label = UILabel(frame: frame)
            label.textAlignment = .center
            label.text = letters
            label.textColor = .white
            label.font = UIFont.systemFont(ofSize: floor(size * 0.4), weight: .semibold)
            view.addSubview(label)
        }
        return view
    }

    private func imageView(_ image: UIImage, width: CGFloat) -> UIImageView {
        let ratio = image.size.width > 0.0 ? image.size.height / image.size.width : 1.0
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.frame = CGRect(origin: CGPoint(), size: CGSize(width: width, height: floor(min(width * 1.4, width * ratio))))
        return view
    }

    private func dateLabel(_ item: YoruShotItem, color: UIColor) -> UILabel? {
        if self.settings.value(.hideDate) != 0 {
            return nil
        }
        return self.label(NSAttributedString(string: item.date, attributes: [.font: UIFont.systemFont(ofSize: 11.0), .foregroundColor: color]), width: 120.0)
    }

    private func body(_ item: YoruShotItem, width: CGFloat, size: CGFloat, color: UIColor, link: UIColor) -> [UIView] {
        var views: [UIView] = []
        if let image = item.image {
            let view = self.imageView(image, width: width)
            view.layer.cornerRadius = 12.0
            views.append(view)
        } else if let mediaTitle = item.mediaTitle {
            views.append(self.label(NSAttributedString(string: mediaTitle, attributes: [.font: UIFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: link]), width: width))
        }
        if !item.text.isEmpty {
            views.append(self.label(self.attributed(item, size: size, color: color, link: link), width: width))
        }
        return views
    }

    private func cards() -> UIView {
        let width = self.width
        let result = UIView()
        var y: CGFloat = 0.0
        for item in self.items {
            let card = UIView()
            card.backgroundColor = self.surfaceColor
            card.layer.cornerRadius = 20.0
            let avatar = self.avatarView(item, size: 40.0)
            let left: CGFloat = avatar == nil ? 16.0 : 68.0
            avatar?.frame.origin = CGPoint(x: 16.0, y: 16.0)
            if let avatar {
                card.addSubview(avatar)
            }
            let status = self.shownStatus(item)
            let name = self.nameView(item, size: 16.0, color: item.nameColor, width: width - left - 16.0 - (status == nil ? 0.0 : yoruShotStatusSize.width + 4.0))
            let date = self.dateLabel(item, color: self.secondaryColor)
            let headerHeight = name.frame.height + (date.flatMap { $0.frame.height + 2.0 } ?? 0.0)
            var height = avatar == nil ? 16.0 : 16.0 + floor((40.0 - headerHeight) / 2.0)
            name.frame.origin = CGPoint(x: left, y: height)
            card.addSubview(name)
            if let status {
                self.statusPlaces.append(YoruShotStatusPlace(status: status, origin: CGPoint(x: name.frame.maxX + 4.0, y: y + name.frame.minY + floor((name.frame.height - yoruShotStatusSize.height) / 2.0))))
            }
            height += name.frame.height + 2.0
            if let date {
                date.frame.origin = CGPoint(x: left, y: height)
                card.addSubview(date)
                height += date.frame.height
            }
            height = max(height, avatar == nil ? 0.0 : 56.0) + 10.0
            for view in self.body(item, width: width - 32.0, size: 17.0, color: self.textColor, link: yoruColor(0x3b8cff)) {
                view.frame.origin = CGPoint(x: 16.0, y: height)
                card.addSubview(view)
                height += view.frame.height + 8.0
            }
            height += 8.0
            card.frame = CGRect(x: 0.0, y: y, width: width, height: height)
            result.addSubview(card)
            y += height + 10.0
        }
        result.bounds = CGRect(origin: CGPoint(), size: CGSize(width: width, height: max(0.0, y - 10.0)))
        return result
    }

    private func code() -> UIView {
        let width = self.width
        let result = UIView()
        result.backgroundColor = yoruColor(0x1e1e2e)
        result.layer.cornerRadius = 14.0
        for (index, color) in [UInt32(0xff5f56), UInt32(0xffbd2e), UInt32(0x27c93f)].enumerated() {
            let dot = UIView(frame: CGRect(x: 16.0 + CGFloat(index) * 20.0, y: 14.0, width: 12.0, height: 12.0))
            dot.backgroundColor = yoruColor(color)
            dot.layer.cornerRadius = 6.0
            result.addSubview(dot)
        }
        let font = UIFont.monospacedSystemFont(ofSize: 14.0, weight: .regular)
        var y: CGFloat = 42.0
        for item in self.items {
            let line = NSMutableAttributedString()
            if self.settings.value(.hideDate) == 0 {
                line.append(NSAttributedString(string: item.date + " ", attributes: [.font: font, .foregroundColor: UIColor(white: 1.0, alpha: 0.4)]))
            }
            let name = self.settings.value(.names) == 2 ? "user" : self.displayName(item)
            line.append(NSAttributedString(string: name, attributes: [.font: UIFont.monospacedSystemFont(ofSize: 14.0, weight: .semibold), .foregroundColor: item.nameColor]))
            if let status = self.shownStatus(item) {
                let nameWidth = ceil(line.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil).width)
                if nameWidth + yoruShotStatusSize.width + 4.0 <= width - 32.0 {
                    let space = NSTextAttachment()
                    space.image = UIImage()
                    space.bounds = CGRect(x: 0.0, y: 0.0, width: yoruShotStatusSize.width + 4.0, height: 1.0)
                    line.append(NSAttributedString(attachment: space))
                    self.statusPlaces.append(YoruShotStatusPlace(status: status, origin: CGPoint(x: 16.0 + nameWidth + 3.0, y: y + floor((ceil(font.lineHeight) - yoruShotStatusSize.height) / 2.0))))
                }
            }
            line.append(NSAttributedString(string: ": ", attributes: [.font: font, .foregroundColor: UIColor(white: 1.0, alpha: 0.6)]))
            var text = item.text
            if let mediaTitle = item.mediaTitle {
                text = text.isEmpty ? "[" + mediaTitle + "]" : "[" + mediaTitle + "] " + text
            }
            line.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(white: 1.0, alpha: 0.92)]))
            let label = self.label(line, width: width - 32.0)
            label.frame.origin = CGPoint(x: 16.0, y: y)
            result.addSubview(label)
            y += label.frame.height + 8.0
        }
        result.bounds = CGRect(origin: CGPoint(), size: CGSize(width: width, height: y + 8.0))
        return result
    }
}
