import Foundation
import UIKit
import Display
import TelegramCore
import YoruSettings

struct YoruShotItem {
    let authorId: Int64
    let name: String
    let username: String?
    let avatar: UIImage?
    let color: UIColor
    let isOutgoing: Bool
    let text: String
    let entities: [MessageTextEntity]
    let image: UIImage?
    let mediaTitle: String?
    let date: String
}

private func yoruColor(_ value: UInt32) -> UIColor {
    return UIColor(rgb: value)
}

private let yoruGradients: [(UInt32, UInt32)] = [
    (0x8e2de2, 0xe100ff),
    (0x2193b0, 0x6dd5ed),
    (0xff512f, 0xf09819),
    (0x11998e, 0x38ef7d),
    (0x0f2027, 0x2c5364),
    (0xee9ca7, 0xffdde1),
]

final class YoruShotRenderer {
    static let width: CGFloat = 390.0

    private let items: [YoruShotItem]
    private let isDark: Bool
    private let settings = YoruShotSettings.shared

    init(items: [YoruShotItem], isDark: Bool) {
        self.items = items
        self.isDark = isDark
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
        let content: UIView
        switch self.settings.value(.style) {
        case 1:
            content = self.cards()
        case 2:
            content = self.code()
        default:
            content = self.bubbles()
        }
        let padding: CGFloat = 20.0
        let size = CGSize(width: YoruShotRenderer.width, height: ceil(content.bounds.height + padding * 2.0))
        content.frame = CGRect(origin: CGPoint(x: padding, y: padding), size: content.bounds.size)
        let container = UIView(frame: CGRect(origin: CGPoint(), size: size))
        let background = self.settings.value(.background)
        if background >= 1 && background <= yoruGradients.count {
            let gradient = CAGradientLayer()
            gradient.frame = container.bounds
            gradient.colors = [yoruColor(yoruGradients[background - 1].0).cgColor, yoruColor(yoruGradients[background - 1].1).cgColor]
            gradient.startPoint = CGPoint(x: 0.0, y: 0.0)
            gradient.endPoint = CGPoint(x: 1.0, y: 1.0)
            container.layer.addSublayer(gradient)
        } else {
            container.backgroundColor = self.isDark ? yoruColor(0x000000) : yoruColor(0xe9edf2)
        }
        container.addSubview(content)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            container.layer.render(in: context.cgContext)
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

    private func nameView(_ item: YoruShotItem, size: CGFloat, color: UIColor, width: CGFloat) -> UIView {
        let label = self.label(NSAttributedString(string: self.displayName(item), attributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color]), width: width)
        label.numberOfLines = 1
        label.frame.size.height = min(label.frame.height, ceil(size * 1.4))
        if self.settings.value(.names) == 2 {
            let cover = UIView(frame: CGRect(origin: CGPoint(), size: CGSize(width: min(width, max(60.0, label.frame.width)), height: label.frame.height)))
            let bar = UIView(frame: cover.bounds.insetBy(dx: 0.0, dy: 3.0))
            bar.backgroundColor = color.withAlphaComponent(0.35)
            bar.layer.cornerRadius = bar.bounds.height / 2.0
            cover.addSubview(bar)
            return cover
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

    private func bubbles() -> UIView {
        let width = YoruShotRenderer.width - 40.0
        let result = UIView()
        var y: CGFloat = 0.0
        let avatarSize: CGFloat = 34.0
        var previousAuthor: Int64?
        for item in self.items {
            let showsAuthor = previousAuthor != item.authorId
            previousAuthor = item.authorId
            let avatar = item.isOutgoing ? nil : self.avatarView(item, size: avatarSize)
            let left: CGFloat = avatar == nil ? 0.0 : avatarSize + 8.0
            let maximum = floor((width - left) * 0.86) - 24.0
            let link = item.isOutgoing ? UIColor.white : yoruColor(0x3b8cff)
            let color = item.isOutgoing ? UIColor.white : self.textColor
            var views = self.body(item, width: maximum, size: 16.0, color: color, link: link)
            if showsAuthor && !item.isOutgoing {
                views.insert(self.nameView(item, size: 14.0, color: item.color, width: maximum), at: 0)
            }
            let date = self.dateLabel(item, color: item.isOutgoing ? UIColor(white: 1.0, alpha: 0.7) : self.secondaryColor)
            var contentWidth = views.map { $0.frame.width }.max() ?? 0.0
            contentWidth = max(contentWidth, date?.frame.width ?? 0.0)
            let bubble = UIView()
            bubble.backgroundColor = item.isOutgoing ? yoruColor(0x6a4cff) : self.surfaceColor
            bubble.layer.cornerRadius = 17.0
            var height: CGFloat = 8.0
            for view in views {
                view.frame.origin = CGPoint(x: 12.0, y: height)
                bubble.addSubview(view)
                height += view.frame.height + 4.0
            }
            if let date {
                date.frame.origin = CGPoint(x: 12.0 + contentWidth - date.frame.width, y: height - 2.0)
                bubble.addSubview(date)
                height += date.frame.height
            }
            height += 6.0
            let bubbleWidth = contentWidth + 24.0
            y += showsAuthor && y > 0.0 ? 10.0 : 0.0
            bubble.frame = CGRect(x: item.isOutgoing ? width - bubbleWidth : left, y: y, width: bubbleWidth, height: height)
            result.addSubview(bubble)
            if let avatar {
                avatar.frame.origin = CGPoint(x: 0.0, y: y + height - avatarSize)
                result.addSubview(avatar)
            }
            y += height + 3.0
        }
        result.bounds = CGRect(origin: CGPoint(), size: CGSize(width: width, height: y))
        return result
    }

    private func cards() -> UIView {
        let width = YoruShotRenderer.width - 40.0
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
            let name = self.nameView(item, size: 16.0, color: self.textColor, width: width - left - 16.0)
            let date = self.dateLabel(item, color: self.secondaryColor)
            let headerHeight = name.frame.height + (date.flatMap { $0.frame.height + 2.0 } ?? 0.0)
            var height = avatar == nil ? 16.0 : 16.0 + floor((40.0 - headerHeight) / 2.0)
            name.frame.origin = CGPoint(x: left, y: height)
            card.addSubview(name)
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
        let width = YoruShotRenderer.width - 40.0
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
            line.append(NSAttributedString(string: name, attributes: [.font: UIFont.monospacedSystemFont(ofSize: 14.0, weight: .semibold), .foregroundColor: item.color]))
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
