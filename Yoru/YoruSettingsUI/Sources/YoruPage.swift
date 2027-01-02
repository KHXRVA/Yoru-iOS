import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import ContextUI
import AppBundle
import UndoUI
import SGItemListUI
import SGStrings
import YoruSettings
import YoruPeerMenu

private struct YoruRowTag: ItemListItemTag {
    let id: Int

    func isEqual(to other: ItemListItemTag) -> Bool {
        guard let other = other as? YoruRowTag else {
            return false
        }
        return self.id == other.id
    }
}

private struct YoruRow: ItemListNodeEntry {
    enum Content {
        case header(String)
        case notice(String)
        case toggle(key: String, title: String, value: Bool, enabled: Bool, set: (Bool) -> Void)
        case choice(title: String, titles: [String], selected: Int, enabled: Bool, select: (Int) -> Void)
        case link(key: String, icon: String?, title: String, label: String, action: () -> Void)
        case button(key: String, title: String, isDestructive: Bool, action: () -> Void)
        case input(text: String, placeholder: String, changed: (String) -> Void)
        case multiline(text: String, placeholder: String, changed: (String) -> Void)
        case slider(key: String, value: Int32, set: (Int32) -> Void)

        var searchText: String? {
            switch self {
            case let .toggle(_, title, _, _, _), let .choice(title, _, _, _, _), let .link(_, _, title, _, _), let .button(_, title, _, _):
                return title
            default:
                return nil
            }
        }

        var id: String {
            switch self {
            case let .header(text):
                return "header:\(text)"
            case let .notice(text):
                return "notice:\(text)"
            case let .toggle(key, _, _, _, _):
                return "toggle:\(key)"
            case let .choice(title, _, _, _, _):
                return "choice:\(title)"
            case let .link(key, _, _, _, _):
                return "link:\(key)"
            case let .button(key, _, _, _):
                return "button:\(key)"
            case let .input(_, placeholder, _):
                return "input:\(placeholder)"
            case let .multiline(_, placeholder, _):
                return "multiline:\(placeholder)"
            case let .slider(key, _, _):
                return "slider:\(key)"
            }
        }
    }

    let stableId: String
    let index: Int
    let section: ItemListSectionId
    let content: Content

    static func ==(lhs: YoruRow, rhs: YoruRow) -> Bool {
        if lhs.stableId != rhs.stableId || lhs.index != rhs.index || lhs.section != rhs.section {
            return false
        }
        switch (lhs.content, rhs.content) {
        case let (.header(lhsText), .header(rhsText)):
            return lhsText == rhsText
        case let (.notice(lhsText), .notice(rhsText)):
            return lhsText == rhsText
        case let (.toggle(lhsKey, lhsTitle, lhsValue, lhsEnabled, _), .toggle(rhsKey, rhsTitle, rhsValue, rhsEnabled, _)):
            return lhsKey == rhsKey && lhsTitle == rhsTitle && lhsValue == rhsValue && lhsEnabled == rhsEnabled
        case let (.choice(lhsTitle, lhsTitles, lhsSelected, lhsEnabled, _), .choice(rhsTitle, rhsTitles, rhsSelected, rhsEnabled, _)):
            return lhsTitle == rhsTitle && lhsTitles == rhsTitles && lhsSelected == rhsSelected && lhsEnabled == rhsEnabled
        case let (.link(lhsKey, lhsIcon, lhsTitle, lhsLabel, _), .link(rhsKey, rhsIcon, rhsTitle, rhsLabel, _)):
            return lhsKey == rhsKey && lhsIcon == rhsIcon && lhsTitle == rhsTitle && lhsLabel == rhsLabel
        case let (.button(lhsKey, lhsTitle, lhsDestructive, _), .button(rhsKey, rhsTitle, rhsDestructive, _)):
            return lhsKey == rhsKey && lhsTitle == rhsTitle && lhsDestructive == rhsDestructive
        case let (.input(lhsText, lhsPlaceholder, _), .input(rhsText, rhsPlaceholder, _)):
            return lhsText == rhsText && lhsPlaceholder == rhsPlaceholder
        case let (.multiline(lhsText, lhsPlaceholder, _), .multiline(rhsText, rhsPlaceholder, _)):
            return lhsText == rhsText && lhsPlaceholder == rhsPlaceholder
        case let (.slider(lhsKey, lhsValue, _), .slider(rhsKey, rhsValue, _)):
            return lhsKey == rhsKey && lhsValue == rhsValue
        default:
            return false
        }
    }

    static func <(lhs: YoruRow, rhs: YoruRow) -> Bool {
        return lhs.index < rhs.index
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let page = arguments as! YoruPage
        switch self.content {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .notice(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .toggle(_, title, value, enabled, set):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, enabled: enabled, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                set(value)
                page.refresh()
            })
        case let .choice(title, titles, selected, enabled, select):
            let index = self.index
            let label = selected >= 0 && selected < titles.count ? titles[selected] : ""
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, enabled: enabled, label: label, sgLabelMaximumNumberOfLines: 2, sectionId: self.section, style: .blocks, disclosureStyle: .optionArrows, action: {
                page.presentChoice(index: index, titles: titles, selected: selected, select: select)
            }, tag: YoruRowTag(id: index))
        case let .link(_, icon, title, label, action):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: icon.flatMap(yoruRowIcon), title: title, label: label, sectionId: self.section, style: .blocks, action: action)
        case let .button(_, title, isDestructive, action):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: isDestructive ? .destructive : .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: action)
        case let .input(text, placeholder, changed):
            let id = self.stableId
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: ""), text: text, placeholder: placeholder, type: .regular(capitalization: false, autocorrection: false), clearType: .always, sectionId: self.section, textUpdated: { text in
                page.typedTexts[id] = text
                changed(text)
                page.refresh()
            }, action: {}, currentText: { [weak page] in
                return page?.typedTexts[id] ?? text
            })
        case let .multiline(text, placeholder, changed):
            let id = self.stableId
            return ItemListMultilineInputItem(presentationData: presentationData, systemStyle: .glass, text: text, placeholder: placeholder, maxLength: nil, sectionId: self.section, style: .blocks, capitalization: false, autocorrection: false, textUpdated: { text in
                page.typedTexts[id] = text
                changed(text)
                page.refresh()
            }, currentText: { [weak page] in
                return page?.typedTexts[id] ?? text
            })
        case let .slider(_, value, set):
            return SliderPercentageItem(theme: presentationData.theme, strings: presentationData.strings, value: value, sectionId: self.section, updated: { value in
                set(value)
                page.refresh()
            })
        }
    }
}

private let yoruSymbolPrefix = "symbol"

func yoruSymbolIcon(_ symbol: String, _ color: UInt32) -> String {
    return "\(yoruSymbolPrefix):\(symbol):\(color)"
}

private func yoruSymbolImage(_ name: String) -> UIImage? {
    let parts = name.components(separatedBy: ":")
    guard parts.count == 3, parts[0] == yoruSymbolPrefix, let color = UInt32(parts[2]), let symbol = UIImage(systemName: parts[1], withConfiguration: UIImage.SymbolConfiguration(pointSize: 15.0, weight: .semibold))?.withTintColor(.white, renderingMode: .alwaysOriginal) else {
        return nil
    }
    let size = CGSize(width: 30.0, height: 30.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        UIColor(rgb: color).setFill()
        UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: size), cornerRadius: 8.0).fill()
        let scale = min(1.0, 21.0 / max(symbol.size.width, symbol.size.height))
        let symbolSize = CGSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
        symbol.draw(in: CGRect(origin: CGPoint(x: (size.width - symbolSize.width) / 2.0, y: (size.height - symbolSize.height) / 2.0), size: symbolSize))
    }
}

private func yoruRowIcon(_ name: String) -> UIImage? {
    if name.hasPrefix(yoruSymbolPrefix + ":") {
        return yoruSymbolImage(name)
    }
    guard let image = UIImage(bundleImageName: name) else {
        return nil
    }
    let size = CGSize(width: 30.0, height: 30.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        image.draw(in: CGRect(origin: CGPoint(), size: size))
    }
}

final class YoruPage {
    let context: AccountContext
    fileprivate weak var controller: ItemListController?
    fileprivate let updates = ValuePromise(true, ignoreRepeated: false)

    fileprivate var observers: [NSObjectProtocol] = []
    fileprivate var typedTexts: [String: String] = [:]

    init(context: AccountContext) {
        self.context = context
    }

    deinit {
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var presentationData: PresentationData {
        return self.context.sharedContext.currentPresentationData.with { $0 }
    }

    var lang: String {
        return self.presentationData.strings.baseLanguageCode
    }

    var viewController: ViewController? {
        return self.controller
    }

    func refresh() {
        self.updates.set(true)
    }

    func push(_ controller: ViewController) {
        (self.controller?.navigationController as? NavigationController)?.pushViewController(controller)
    }

    func close() {
        let _ = (self.controller?.navigationController as? NavigationController)?.popViewController(animated: true)
    }

    func open(_ username: String) {
        self.context.sharedContext.openExternalUrl(context: self.context, urlContext: .generic, url: "https://t.me/" + username, forceExternal: false, presentationData: self.presentationData, navigationController: self.controller?.navigationController as? NavigationController, dismissInput: {})
    }

    func alert(_ text: String) {
        self.controller?.present(textAlertController(context: self.context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: self.presentationData.strings.Common_OK, action: {})]), in: .window(.root))
    }

    func confirm(_ text: String, actionTitle: String, isDestructive: Bool = true, action: @escaping () -> Void) {
        self.controller?.present(textAlertController(context: self.context, title: nil, text: text, actions: [
            TextAlertAction(type: .genericAction, title: self.presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: isDestructive ? .destructiveAction : .defaultAction, title: actionTitle, action: action),
        ]), in: .window(.root))
    }

    func askForRestart() {
        let lang = self.lang
        self.controller?.present(UndoOverlayController(presentationData: self.presentationData, content: .info(title: nil, text: i18n("Common.RestartRequired", lang), timeout: nil, customUndoText: i18n("Common.RestartNow", lang)), elevatedLayout: false, action: { action in
            if action == .undo {
                exit(0)
            }
            return true
        }), in: .window(.root))
    }

    fileprivate func presentChoice(index: Int, titles: [String], selected: Int, select: @escaping (Int) -> Void) {
        guard let controller = self.controller else {
            return
        }
        let tag = YoruRowTag(id: index)
        var sourceNode: ItemListDisclosureItemNode?
        controller.forEachItemNode { node in
            if let node = node as? ItemListDisclosureItemNode, node.tag?.isEqual(to: tag) == true {
                sourceNode = node
            }
        }
        guard let sourceNode else {
            return
        }
        let items: [ContextMenuItem] = titles.enumerated().map { index, title in
            return .action(ContextMenuActionItem(text: title, icon: { theme in
                return index == selected ? generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Check"), color: theme.contextMenu.primaryColor) : UIImage()
            }, action: { [weak self] _, dismiss in
                dismiss(.default)
                select(index)
                self?.refresh()
            }))
        }
        let contextController = makeContextController(presentationData: self.presentationData, source: .reference(YoruChoiceSource(sourceView: sourceNode.labelNode.view)), items: .single(ContextController.Items(content: .list(items))))
        controller.presentInGlobalOverlay(contextController, with: nil)
    }
}

private final class YoruChoiceSource: ContextReferenceContentSource {
    private let sourceView: UIView

    init(sourceView: UIView) {
        self.sourceView = sourceView
    }

    func transitionInfo() -> ContextControllerReferenceViewInfo? {
        return ContextControllerReferenceViewInfo(referenceView: self.sourceView, contentAreaInScreenSpace: mainWindowScreenBounds, insets: UIEdgeInsets(top: -4.0, left: 0.0, bottom: -4.0, right: 0.0))
    }
}

final class YoruRows {
    let page: YoruPage
    let lang: String
    let presentationData: PresentationData
    private var section: ItemListSectionId = 0
    private var idCounts: [String: Int] = [:]
    private var filter: (query: String, page: String, group: String?, isShown: Bool)?
    fileprivate var rows: [YoruRow] = []

    fileprivate init(page: YoruPage, presentationData: PresentationData) {
        self.page = page
        self.presentationData = presentationData
        self.lang = presentationData.strings.baseLanguageCode
    }

    func search(_ query: String, page: String, _ build: (YoruRows) -> Void) {
        self.filter = (query, page, nil, false)
        build(self)
        self.filter = nil
    }

    private func startsNewBlock(_ content: YoruRow.Content) -> Bool {
        guard self.rows.count > 1, let last = self.rows.last, last.section == self.section, case .notice = last.content else {
            return false
        }
        if case .notice = content {
            return false
        }
        if case .header = self.rows[self.rows.count - 2].content {
            return false
        }
        return true
    }

    private func add(_ content: YoruRow.Content) {
        if let filter = self.filter {
            guard let text = content.searchText, yoruTextMatches([text, filter.group].compactMap { $0 }, query: filter.query) else {
                return
            }
            self.filter = nil
            if !filter.isShown {
                self.section += 1
                self.add(.header([filter.page, filter.group].compactMap { $0 }.joined(separator: " \u{00B7} ").uppercased()))
            }
            self.add(content)
            self.filter = (filter.query, filter.page, filter.group, true)
            return
        }
        if self.startsNewBlock(content) {
            self.section += 1
        }
        let id = content.id
        let count = self.idCounts[id] ?? 0
        self.idCounts[id] = count + 1
        let stableId = count == 0 ? id : "\(id)#\(count)"
        switch content {
        case let .input(text, _, _), let .multiline(text, _, _):
            self.page.typedTexts[stableId] = text
        default:
            break
        }
        self.rows.append(YoruRow(stableId: stableId, index: self.rows.count, section: self.section, content: content))
    }

    var count: Int {
        return self.rows.count
    }

    func text(_ key: String) -> String {
        return yoruText(key, self.lang)
    }

    func group(_ key: String? = nil) {
        if let filter = self.filter {
            let title = key.map { self.text($0) }
            self.filter = (filter.query, filter.page, title, filter.isShown && title == filter.group)
            return
        }
        self.section += 1
        if let key {
            self.add(.header(self.text(key).uppercased()))
        }
    }

    func toggle(_ key: String, _ value: Bool, enabled: Bool = true, _ set: @escaping (Bool) -> Void) {
        self.add(.toggle(key: key, title: self.text(key), value: value, enabled: enabled, set: set))
    }

    func toggle(id: String, title: String, _ value: Bool, enabled: Bool = true, _ set: @escaping (Bool) -> Void) {
        self.add(.toggle(key: id, title: title, value: value, enabled: enabled, set: set))
    }

    func flag(_ flag: YoruFlag, enabled: Bool = true, changed: @escaping () -> Void = {}) {
        let offText = flag.remoteFeature.flatMap { YoruRemote.shared.offText($0, lang: self.lang) }
        self.toggle("flag.\(flag.rawValue)", flag.isChosen, enabled: enabled && offText == nil) { value in
            flag.set(value)
            changed()
        }
        if let offText {
            self.note(offText)
        }
    }

    func remote(_ feature: YoruRemote.Feature) {
        if let text = YoruRemote.shared.offText(feature, lang: self.lang) {
            self.note(text)
        }
    }

    func choice(_ key: String, titles: [String], selected: Int, enabled: Bool = true, _ select: @escaping (Int) -> Void) {
        self.add(.choice(title: self.text(key), titles: titles, selected: selected, enabled: enabled, select: select))
    }

    func slider(_ key: String, _ value: Int32, _ set: @escaping (Int32) -> Void) {
        self.add(.slider(key: key, value: value, set: set))
    }

    func link(_ key: String, icon: String? = nil, label: String = "", _ action: @escaping () -> Void) {
        self.add(.link(key: key, icon: icon, title: self.text(key), label: label, action: action))
    }

    func link(id: String, icon: String? = nil, title: String, label: String = "", _ action: @escaping () -> Void) {
        self.add(.link(key: id, icon: icon, title: title, label: label, action: action))
    }

    func button(_ key: String, suffix: String = "", destructive: Bool = false, _ action: @escaping () -> Void) {
        self.add(.button(key: key, title: self.text(key) + suffix, isDestructive: destructive, action: action))
    }

    func input(_ text: String, placeholder: String, _ changed: @escaping (String) -> Void) {
        self.add(.input(text: text, placeholder: self.text(placeholder), changed: changed))
    }

    func multiline(_ text: String, placeholder: String, _ changed: @escaping (String) -> Void) {
        self.add(.multiline(text: text, placeholder: self.text(placeholder), changed: changed))
    }

    func note(_ text: String) {
        self.add(.notice(text))
    }

    func button(id: String, title: String, destructive: Bool = false, _ action: @escaping () -> Void) {
        self.add(.button(key: id, title: title, isDestructive: destructive, action: action))
    }

    func choice(title: String, titles: [String], selected: Int, _ select: @escaping (Int) -> Void) {
        self.add(.choice(title: title, titles: titles, selected: selected, enabled: true, select: select))
    }

    func field(_ text: String, title: String, _ changed: @escaping (String) -> Void) {
        self.add(.input(text: text, placeholder: title, changed: changed))
    }

    func notice(_ key: String) {
        self.add(.notice(self.text(key)))
    }
}

func yoruAlert(context: AccountContext, title: String?, text: String, actionTitle: String?, action: @escaping () -> Void) -> ViewController {
    let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
    var actions: [TextAlertAction] = []
    if let actionTitle {
        actions.append(TextAlertAction(type: .genericAction, title: strings.Common_Cancel, action: {}))
        actions.append(TextAlertAction(type: .defaultAction, title: actionTitle, action: action))
    } else {
        actions.append(TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: action))
    }
    return textAlertController(context: context, title: title, text: text, actions: actions)
}

func yoruPageController(context: AccountContext, title: @escaping (String) -> String, observes: [Notification.Name] = [], done: ((YoruPage) -> Void)? = nil, setup: (YoruPage) -> Void = { _ in }, rows: @escaping (YoruRows) -> Void) -> ViewController {
    let page = YoruPage(context: context)
    let signal = combineLatest(queue: .mainQueue(), page.updates.get(), context.sharedContext.presentationData)
    |> map { _, presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let builder = YoruRows(page: page, presentationData: presentationData)
        rows(builder)
        var rightButton: ItemListNavigationButton?
        if let done {
            rightButton = ItemListNavigationButton(content: .text(presentationData.strings.Common_Done), style: .bold, enabled: true, action: {
                done(page)
            })
        }
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(title(presentationData.strings.baseLanguageCode)), leftNavigationButton: nil, rightNavigationButton: rightButton, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: builder.rows, style: .blocks, ensureVisibleItemTag: nil, initialScrollToItem: nil)
        return (controllerState, (listState, page))
    }
    let controller = ItemListController(context: context, state: signal)
    page.controller = controller
    for name in observes.filter({ $0 != YoruRemote.didChangeNotification }) + [YoruRemote.didChangeNotification] {
        page.observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: { [weak page] _ in
            page?.refresh()
        }))
    }
    setup(page)
    YoruRemoteLoader.shared.askSoon()
    return controller
}
