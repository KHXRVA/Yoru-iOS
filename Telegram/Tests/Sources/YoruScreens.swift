import XCTest
import Foundation
import UIKit

@MainActor
final class YoruScreens: XCTestCase {
    private let folder = "/tmp/yoru-screens"
    private var app: XCUIApplication!
    private var index = 0
    private var prefix = ""

    private let english: [String: String] = [
        "ghost": "Ghost Settings", "saving": "Deleted and Edited", "media": "Deleted Media", "filters": "Filters",
        "plugins": "Plugins", "notifications": "Notifications", "chats": "Chats", "sending": "Sending", "mediaSettings": "Photos, Videos and Calls",
        "stickers": "Stickers and Emoji", "lists": "Chat List and Tabs", "look": "Profile and Colors", "bots": "Links, Ads and Bots",
        "messageMenu": "Message Menu", "notifyMethod": "Method", "notifyPush": "Through Yoru Push", "notifyBark": "Through the Bark App", "revive": "Bring It Back with Shortcuts", "search": "Search Settings", "searchText": "react",
        "add": "Add Filter", "shadow": "Shadow Ban", "pinned": "Reactions for Chats", "shotButton": "Screenshot",
        "install": "Install", "quality": "Voice Quality", "silent": "Send Without Sound", "mark": "Deleted Mark",
        "details": "Details", "shot": "Message Screenshot", "history": "Edit History",
        "filtersOn": "Enable Filters", "filtersInChats": "Filter in Chats and Groups", "removePlugin": "Delete Plugin", "deletedList": "View Deleted",
        "bubbles": "Message Bubbles", "other": "Other", "sync": "Sync", "createChannel": "Create a Channel", "pinnedOn": "My Reactions First", "blockedPlugin": "Word Counter", "runWidget": "Run",
    ]
    private let russian: [String: String] = [
        "ghost": "Настройки призрака", "saving": "Удалённые и правки", "media": "Медиа удалённых", "filters": "Фильтры",
        "plugins": "Плагины", "notifications": "Уведомления", "chats": "Чаты", "sending": "Отправка", "mediaSettings": "Фото, видео и звонки",
        "stickers": "Стикеры и эмодзи", "lists": "Список чатов и вкладки", "look": "Профиль и цвета", "bots": "Ссылки, реклама и боты",
        "messageMenu": "Меню сообщения", "notifyMethod": "Способ", "notifyPush": "Через Yoru Push", "notifyBark": "Через приложение Bark", "revive": "Возвращать через «Команды»", "search": "Поиск по настройкам", "searchText": "emoji",
        "add": "Добавить фильтр", "shadow": "Теневой бан", "pinned": "Реакции для чатов", "shotButton": "Скриншот",
        "install": "Установить", "quality": "Качество голосовых", "silent": "Отправка без звука", "mark": "Пометка удалённых",
        "details": "Подробности", "shot": "Скриншот сообщений", "history": "История правок",
        "filtersOn": "Включить фильтры", "filtersInChats": "Фильтровать в чатах и группах", "removePlugin": "Удалить плагин", "deletedList": "Посмотреть удалёнки",
        "bubbles": "Пузыри сообщений", "other": "Другое", "sync": "Синхронизация", "createChannel": "Создать канал", "pinnedOn": "Свои реакции первыми", "blockedPlugin": "Счётчик слов", "runWidget": "Запустить",
    ]
    private var words: [String: String] = [:]

    func testScreens() throws {
        self.continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: self.folder, withIntermediateDirectories: true)
        self.walkWelcome()
        self.walkAccount(prefix: "light-en", isDark: false, isRussian: false)
        self.walkAccount(prefix: "dark-ru", isDark: true, isRussian: true)
        XCUIDevice.shared.appearance = .light
        self.note("finished")
    }

    private func start(_ arguments: [String]) {
        if self.app != nil {
            self.app.terminate()
        }
        self.app = XCUIApplication()
        self.app.launchArguments = ["--ui-test"] + arguments
        self.app.launch()
    }

    private func walkWelcome() {
        self.words = self.english
        self.prefix = "welcome"
        XCUIDevice.shared.appearance = .light
        self.start([])
        let button = self.app.buttons["Auth.Welcome.StartButton"]
        if button.waitForExistence(timeout: 30.0) {
            sleep(2)
            self.capture("start")
            self.app.swipeLeft()
            sleep(1)
            self.capture("second")
        } else {
            self.capture("missing")
        }
    }

    private func walkAccount(prefix: String, isDark: Bool, isRussian: Bool) {
        self.prefix = prefix
        self.words = isRussian ? self.russian : self.english
        XCUIDevice.shared.appearance = isDark ? .dark : .light
        self.start(["--yoru-demo"] + (isRussian ? ["--yoru-demo-russian"] : []) + (isDark ? ["--yoru-demo-dark"] : []))
        let chat = self.row("Alice Moon")
        let _ = chat.waitForExistence(timeout: 40.0)
        self.dismissSystemAlerts()
        self.dismissIntroductions()
        self.capture("chats")
        let closeNotice = self.app.buttons["Close"].firstMatch
        if closeNotice.exists && closeNotice.isHittable {
            closeNotice.tap()
            sleep(2)
            self.capture("chats-notice-closed")
        }
        self.walkChatList()
        self.walkChat()
        self.openChat("Night Walks", name: "group")
        self.openChat("City News", name: "channel")
        self.openChat("Maximilian", name: "unread")
        if self.isSecondPass {
            self.walkWidget()
        }
        self.walkSettings()
        self.capture("end")
    }

    private func word(_ key: String) -> String {
        return self.words[key] ?? key
    }

    private func note(_ text: String) {
        let path = self.folder + "/log.txt"
        let line = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        try? (line + text + "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    private func capture(_ name: String) {
        self.index += 1
        let title = String(format: "%03d-%@-%@", self.index, self.prefix, name)
        let screenshot = XCUIScreen.main.screenshot()
        try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: self.folder + "/" + title + ".png"))
        try? self.app.debugDescription.write(toFile: self.folder + "/" + title + ".txt", atomically: true, encoding: .utf8)
        if self.app.state != .runningForeground {
            self.note("NOT RUNNING at " + title)
            XCTFail("The app is not running at " + title)
            self.app.activate()
            sleep(5)
        }
    }

    private var isSecondPass: Bool {
        return self.prefix.hasPrefix("dark")
    }

    private func content() -> Data? {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else {
            return nil
        }
        let top = image.height / 8
        return image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: image.height - top)).flatMap { UIImage(cgImage: $0).pngData() }
    }

    private func flip(_ label: String) {
        let target = self.element(label)
        guard target.waitForExistence(timeout: 4.0) else {
            self.note("MISSING " + label + " in " + self.prefix)
            return
        }
        let before = target.value as? String
        for _ in 0 ..< 2 {
            target.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.5)).tap()
            sleep(1)
            let after = self.element(label).value as? String
            if before == nil || after != before {
                return
            }
            self.note("SAME " + label + " in " + self.prefix)
        }
    }

    private func captureWhole(_ name: String) {
        self.capture(name)
        var previous = self.content()
        for page in 1 ... 5 {
            self.app.swipeUp()
            sleep(1)
            let current = self.content()
            if current == previous {
                break
            }
            previous = current
            self.capture(name + "-\(page)")
        }
        for _ in 0 ..< 5 {
            self.app.swipeDown()
        }
    }

    private func element(_ label: String) -> XCUIElement {
        return self.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + ",")).firstMatch
    }

    private func row(_ title: String) -> XCUIElement {
        return self.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    private func message(_ text: String) -> XCUIElement {
        return self.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        return self.app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    @discardableResult
    private func tap(_ label: String, scrolls: Int = 5) -> Bool {
        let target = self.element(label)
        let _ = target.waitForExistence(timeout: 4.0)
        for attempt in 0 ... scrolls {
            if target.exists && target.isHittable {
                target.tap()
                sleep(1)
                return true
            }
            if attempt < scrolls {
                self.app.swipeUp()
            }
        }
        self.note("MISSING " + label + " in " + self.prefix)
        return false
    }

    private func back() {
        self.closeMenu()
        let button = self.app.buttons["Back"].firstMatch
        if button.exists && button.isHittable {
            button.tap()
        } else {
            self.point(0.0, 0.5).press(forDuration: 0.05, thenDragTo: self.point(0.9, 0.5))
        }
        sleep(1)
    }

    private func closeMenu() {
        let area = self.app.buttons["Dismiss Context Menu"].firstMatch
        for (x, y) in [(0.985, 0.13), (0.015, 0.13), (0.015, 0.93), (0.985, 0.97)] as [(CGFloat, CGFloat)] {
            guard area.exists else {
                return
            }
            self.point(x, y).tap()
            sleep(1)
        }
        if area.exists {
            self.capture("stuck-menu")
        }
    }

    private func closeSheet() {
        let bar = self.app.navigationBars.firstMatch
        if bar.exists {
            let buttons = bar.buttons
            for title in ["Done", "Готово", "Close", "Закрыть", "Cancel", "Отмена"] where buttons[title].exists {
                buttons[title].tap()
                sleep(1)
                return
            }
            if buttons.count != 0 {
                buttons.element(boundBy: 0).tap()
                sleep(1)
                return
            }
        }
        self.point(0.5, 0.12).press(forDuration: 0.05, thenDragTo: self.point(0.5, 0.95))
        sleep(1)
    }

    private func openTab(_ title: String, position: CGFloat) {
        let button = self.app.buttons[title].firstMatch
        if button.exists && button.isHittable {
            button.tap()
        } else {
            self.note("TAB BY POSITION " + title + " in " + self.prefix)
            self.point(position, 0.95).tap()
        }
        sleep(2)
    }

    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0 ..< 3 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 3.0) else {
                return
            }
            let button = alert.buttons.element(boundBy: 0)
            guard button.exists else {
                return
            }
            button.tap()
        }
    }

    private func dismissIntroductions() {
        for title in ["Skip", "Not Now", "Later", "Continue", "OK"] {
            let button = self.app.buttons[title].firstMatch
            if button.exists && button.isHittable {
                self.capture("introduction")
                button.tap()
                sleep(1)
            }
        }
    }

    private func walkChatList() {
        let chat = self.row("Alice Moon")
        guard chat.exists else {
            self.note("NO CHATS in " + self.prefix)
            return
        }
        chat.press(forDuration: 1.2)
        sleep(1)
        self.capture("chats-menu")
        if self.tap("Yoru", scrolls: 0) {
            self.capture("chats-menu-yoru")
        }
        self.closeMenu()
    }

    private func openChat(_ title: String, name: String) {
        let chat = self.row(title)
        guard chat.waitForExistence(timeout: 5.0), chat.isHittable else {
            self.capture("no-" + name)
            return
        }
        chat.tap()
        sleep(2)
        self.capture(name)
        self.back()
    }

    private func walkShot() {
        let steps = self.isSecondPass ? [("Имена", "Закрасить"), ("Время", "Скрыть время"), ("Стиль", "Карточки"), ("Имена", "Показывать"), ("Стиль", "Окно кода")] : [("Names", "Cover"), ("Time", "Hide Time"), ("Style", "Cards"), ("Names", "Show"), ("Style", "Code Window")]
        for (index, (button, item)) in steps.enumerated() {
            let target = self.app.buttons[button].firstMatch
            guard target.waitForExistence(timeout: 3.0) else {
                self.note("MISSING " + button + " in " + self.prefix)
                continue
            }
            target.tap()
            sleep(1)
            let option = self.app.buttons[item].firstMatch
            if option.exists {
                option.tap()
            } else {
                self.note("MISSING " + item + " in " + self.prefix)
                self.point(0.5, 0.3).tap()
            }
            sleep(1)
            self.capture("message-shot-\(index + 1)")
        }
        for (button, item) in self.isSecondPass ? [("Стиль", "Как в чате"), ("Время", "Показывать время")] : [("Style", "As in Chat"), ("Time", "Show Time")] {
            self.app.buttons[button].firstMatch.tap()
            sleep(1)
            self.app.buttons[item].firstMatch.tap()
            sleep(1)
        }
    }

    private func walkWidget() {
        let chat = self.row("Weather Bot")
        guard chat.waitForExistence(timeout: 5.0), chat.isHittable else {
            self.capture("no-widget")
            return
        }
        chat.tap()
        sleep(2)
        self.capture("widget")
        let button = self.app.buttons[self.word("runWidget")].firstMatch
        if button.exists && button.isHittable {
            button.tap()
            sleep(3)
            self.capture("widget-running")
        } else {
            self.note("MISSING widget button in " + self.prefix)
        }
        self.back()
    }

    private func openMenu(_ text: String, name: String) -> Bool {
        let target = self.message(text)
        guard target.waitForExistence(timeout: 5.0) else {
            self.note("NO MESSAGE " + text + " in " + self.prefix)
            return false
        }
        target.press(forDuration: 1.2)
        sleep(1)
        self.capture(name)
        return true
    }

    private func walkChat() {
        let chat = self.row("Alice Moon")
        guard chat.exists else {
            return
        }
        chat.tap()
        sleep(3)
        self.capture("chat")
        self.app.swipeDown()
        sleep(1)
        self.capture("chat-older")
        self.app.swipeUp()
        sleep(1)

        if self.openMenu("This one was deleted", name: "deleted-menu") {
            if self.tap("Yoru", scrolls: 0) {
                self.capture("deleted-menu-yoru")
                if self.tap(self.word("details"), scrolls: 0) {
                    sleep(1)
                    self.capture("details")
                    self.closeSheet()
                } else {
                    self.closeMenu()
                }
            } else {
                self.closeMenu()
            }
        }
        if self.openMenu("Let us meet at ten", name: "edited-menu") {
            if self.tap(self.word("history"), scrolls: 0) {
                sleep(1)
                self.capture("edit-history")
                self.closeSheet()
            } else {
                self.closeMenu()
            }
        }
        if self.openMenu("Look at this", name: "link-menu") {
            if self.tap("Yoru", scrolls: 0) {
                self.capture("link-menu-yoru")
                if self.tap(self.word("shotButton"), scrolls: 0) {
                    sleep(4)
                    self.capture("message-shot")
                    self.walkShot()
                    self.closeSheet()
                } else {
                    self.closeMenu()
                }
            } else {
                self.closeMenu()
            }
        }
        let input = self.app.textViews.firstMatch
        if self.openMenu("This one was deleted", name: "deleted-reply-menu") {
            if self.tap("Reply", scrolls: 0), input.waitForExistence(timeout: 5.0) {
                input.tap()
                input.typeText("Sure")
                self.tap("Send", scrolls: 0)
                sleep(1)
                self.capture("deleted-reply")
            } else {
                self.closeMenu()
            }
        }
        if self.openMenu("Let us meet at ten", name: "select-menu") {
            if self.tap("Select", scrolls: 0) {
                self.message("Look at this").tap()
                sleep(1)
                self.capture("selection")
                if self.tap(self.word("shot"), scrolls: 0) {
                    sleep(4)
                    self.capture("selection-shot")
                    self.closeSheet()
                }
                if self.app.buttons["Cancel"].firstMatch.exists {
                    self.app.buttons["Cancel"].firstMatch.tap()
                    sleep(1)
                }
            } else {
                self.closeMenu()
            }
        }
        if input.waitForExistence(timeout: 5.0) {
            input.tap()
            input.typeText(self.isSecondPass ? ".calc 2+2*2" : "2+2=")
            sleep(1)
            self.capture("chat-typing")
            if self.isSecondPass, self.tap("Send", scrolls: 0) {
                sleep(1)
                self.capture("chat-command")
            }
        } else {
            self.capture("no-input")
        }

        self.point(0.5, 0.095).tap()
        sleep(3)
        self.captureWhole("profile")
        if self.tap("Yoru", scrolls: 0) {
            self.capture("profile-badge")
            sleep(4)
        }
        let identifier = self.element("ID")
        if identifier.waitForExistence(timeout: 2.0) {
            identifier.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            sleep(8)
            self.capture("profile-date")
            self.capture("profile-date-later")
            sleep(4)
            identifier.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
            self.capture("profile-copied")
            sleep(4)
        } else {
            self.note("MISSING ID in " + self.prefix)
        }
        if self.tap("More", scrolls: 0) {
            self.capture("profile-menu")
            if self.tap("Yoru", scrolls: 0) {
                self.capture("profile-menu-yoru")
                if self.tap(self.word("deletedList"), scrolls: 0) {
                    sleep(2)
                    self.capture("deleted-list")
                    self.back()
                }
            }
            self.closeMenu()
        }
        self.back()
        self.capture("chat-again")
        self.back()
        self.capture("chats-again")
    }

    private func walkSettings() {
        self.openTab("Settings", position: 0.66)
        self.captureWhole("settings")
        guard self.tap("Yoru") else {
            self.capture("no-yoru")
            return
        }
        self.captureWhole("yoru")
        self.walkSearch()
        for key in ["ghost", "saving", "sync", "filters", "notifications", "chats", "sending", "mediaSettings", "stickers", "lists", "look", "bots", "plugins", "other"] {
            guard self.tap(self.word(key)) else {
                self.capture("missing-" + key)
                continue
            }
            self.captureWhole(key)
            self.walkInside(key)
            self.back()
        }
        self.capture("yoru-end")
        self.back()
        self.walkAppearance()
        if self.tap("Language", scrolls: 8) {
            sleep(1)
            self.capture("language")
            self.back()
        }
    }

    private func walkAppearance() {
        guard self.tap("Appearance", scrolls: 8) else {
            self.capture("no-appearance")
            return
        }
        self.capture("appearance")
        if self.tap("Chat Themes", scrolls: 1) {
            self.captureWhole("chat-themes")
            if self.tap("Edit Current Theme", scrolls: 8) {
                sleep(2)
                self.capture("theme-editor")
                if self.tap("Messages", scrolls: 0) {
                    self.capture("theme-editor-messages")
                }
                self.tap("Cancel", scrolls: 0)
                sleep(1)
            }
            self.back()
        }
        self.flip(self.word("bubbles"))
        self.capture("appearance-no-bubbles")
        self.back()
        self.openTab("Chats", position: 0.33)
        self.openChat("Alice Moon", name: "chat-no-bubbles")
        self.openTab("Settings", position: 0.66)
        if self.tap("Appearance", scrolls: 8) {
            self.flip(self.word("bubbles"))
            self.capture("appearance-bubbles-back")
            self.back()
        }
    }

    private func walkSearch() {
        let field = self.app.textFields.firstMatch
        guard field.waitForExistence(timeout: 4.0) else {
            self.note("MISSING search in " + self.prefix)
            return
        }
        let text = self.word("searchText")
        field.tap()
        field.typeText(text)
        sleep(2)
        self.capture("yoru-search")
        let typed = field.value as? String ?? ""
        if typed != text {
            self.note("LOST letters in search: " + typed + " instead of " + text)
        }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count) + "\n")
        sleep(2)
        self.capture("yoru-search-cleared")
        let rest = field.value as? String ?? ""
        if !rest.isEmpty && rest != field.placeholderValue {
            self.note("LEFT letters in search: " + rest)
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: rest.count))
            sleep(2)
        }
    }

    private func openSyncLink(accountId: Int64, name: String, button: String) {
        guard let url = URL(string: "yoru-sync:1:\(accountId):1234567890:-5:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8") else {
            self.note("MISSING link " + name)
            return
        }
        guard #available(iOS 16.4, *) else {
            return
        }
        XCUIDevice.shared.system.open(url)
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if question.waitForExistence(timeout: 3.0) {
            question.buttons.element(boundBy: question.buttons.count - 1).tap()
        }
        let answer = self.app.buttons[button].firstMatch
        if !answer.waitForExistence(timeout: 8.0) {
            self.note("MISSING answer to " + name + " in " + self.prefix)
        }
        self.capture(name)
        if answer.exists {
            answer.tap()
            sleep(1)
        }
    }

    private func walkChoice(_ key: String) {
        if self.tap(self.word(key)) {
            self.capture("choice-" + key)
            self.closeMenu()
        }
    }

    private func walkInside(_ key: String) {
        switch key {
        case "ghost":
            self.walkChoice("silent")
        case "saving":
            self.walkChoice("mark")
            if self.tap(self.word("media")) {
                self.captureWhole("media")
                self.back()
            }
        case "notifications":
            if self.tap(self.word("revive")) {
                self.capture("notifications-revive")
                self.back()
            }
            for _ in 0 ..< 3 {
                self.app.swipeDown()
            }
            self.walkChoice("notifyMethod")
            for (key, name) in [("notifyBark", "bark"), ("notifyPush", "push")] {
                if self.tap(self.word("notifyMethod")), self.tap(self.word(key), scrolls: 0) {
                    self.captureWhole("notifications-" + name)
                }
            }
        case "filters":
            if !self.isSecondPass {
                self.flip(self.word("filtersOn"))
                self.flip(self.word("filtersInChats"))
            }
            if self.tap(self.word("add")) {
                self.capture("filters-new")
                let field = self.app.textViews.firstMatch
                if !self.isSecondPass, field.exists {
                    field.tap()
                    field.typeText("torches")
                    self.tap("Done", scrolls: 0)
                } else {
                    self.back()
                }
                self.captureWhole("filters-added")
            }
            if self.tap(self.word("shadow")) {
                self.capture("filters-shadow")
                self.back()
            }
        case "chats":
            if self.tap(self.word("messageMenu")) {
                self.captureWhole("chats-menu-settings")
                self.back()
            }
            for _ in 0 ..< 4 {
                self.app.swipeDown()
            }
            if self.tap(self.word("pinned")) {
                guard self.element(self.word("pinnedOn")).waitForExistence(timeout: 10.0) else {
                    self.capture("chats-pinned-missing")
                    return
                }
                self.capture("chats-pinned")
                if !self.isSecondPass {
                    self.flip(self.word("pinnedOn"))
                }
                self.point(0.5, 0.36).tap()
                sleep(3)
                self.capture("chats-pinned-keyboard")
                self.back()
                self.capture("chats-pinned-back")
            }
        case "plugins":
            let plugin = "Calculator"
            guard self.tap(plugin) else {
                return
            }
            if self.app.buttons[self.word("install")].firstMatch.exists {
                self.capture("plugins-install")
                self.tap(self.word("install"), scrolls: 0)
                sleep(1)
                self.capture("plugins-installed")
                self.app.swipeDown()
                guard self.tap(plugin) else {
                    return
                }
            }
            self.captureWhole("plugins-page")
            if self.isSecondPass, self.tap(self.word("removePlugin")) {
                self.capture("plugins-remove")
                let buttons = self.app.buttons.matching(NSPredicate(format: "label == %@", self.word("removePlugin")))
                buttons.element(boundBy: buttons.count - 1).tap()
                sleep(2)
                self.capture("plugins-removed")
            } else {
                self.back()
            }
            if self.tap(self.word("blockedPlugin")) {
                self.capture("plugins-blocked")
                let button = self.app.buttons["OK"].firstMatch
                if button.exists {
                    button.tap()
                    sleep(1)
                }
            }
        case "mediaSettings":
            self.walkChoice("quality")
        case "sync":
            if self.tap(self.word("createChannel")) {
                self.capture("sync-warning")
                let button = self.app.buttons["Cancel"].firstMatch
                if button.exists {
                    button.tap()
                    sleep(1)
                }
            }
            self.openSyncLink(accountId: 1000001, name: "sync-link", button: "Cancel")
            self.openSyncLink(accountId: 5, name: "sync-link-wrong", button: "OK")
        case "other":
            if self.tap("Tron") {
                sleep(2)
                self.capture("other-wallet")
                let close = self.app.buttons["Close"].firstMatch
                if close.exists && close.isHittable {
                    close.tap()
                    sleep(1)
                } else {
                    self.closeSheet()
                }
                self.capture("other-closed")
            }
        default:
            break
        }
    }
}
