import XCTest
import Foundation

@MainActor
final class YoruScreens: XCTestCase {
    private let folder = "/tmp/yoru-screens"
    private var app: XCUIApplication!
    private var index = 0
    private var prefix = ""

    private let english: [String: String] = [
        "settings": "Settings", "language": "Language", "saved": "Saved Messages",
        "ghost": "Ghost Settings", "saving": "Deleted and Edited", "media": "Deleted Media", "filters": "Filters",
        "appearance": "Appearance", "plugins": "Plugins", "general": "General", "more": "More",
        "add": "Add Filter", "shadow": "Shadow Ban", "pinned": "Reactions for Chats", "example": "Example: Calculator",
        "install": "Install", "calculator": "Calculator", "quality": "Voice Quality", "silent": "Send Without Sound",
        "details": "Details", "shot": "Message Screenshot", "send": "Send", "back": "Back", "done": "Done",
    ]
    private let russian: [String: String] = [
        "settings": "Настройки", "language": "Язык", "saved": "Избранное",
        "ghost": "Настройки призрака", "saving": "Удалённые и правки", "media": "Медиа удалённых", "filters": "Фильтры",
        "appearance": "Оформление", "plugins": "Плагины", "general": "Общие", "more": "Дополнительно",
        "add": "Добавить фильтр", "shadow": "Теневой бан", "pinned": "Реакции для чатов", "example": "Пример: калькулятор",
        "install": "Установить", "calculator": "Calculator", "quality": "Качество голосовых", "silent": "Отправка без звука",
        "details": "Подробности", "shot": "Скриншот сообщения", "send": "Отправить", "back": "Назад", "done": "Готово",
    ]
    private var words: [String: String] = [:]

    func testScreens() throws {
        self.continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: self.folder, withIntermediateDirectories: true)
        self.words = self.english
        XCUIDevice.shared.appearance = .light
        self.app = XCUIApplication()
        self.app.launchArguments.append("--ui-test")
        self.app.launch()
        self.signIn()
        self.prefix = "light-en"
        self.walkSettings(deep: true)
        self.walkChat()
        XCUIDevice.shared.appearance = .dark
        self.prefix = "dark-en"
        self.walkSettings(deep: false)
        XCUIDevice.shared.appearance = .light
        if self.switchToRussian() {
            self.words = self.russian
            self.prefix = "light-ru"
            self.walkSettings(deep: true)
            self.walkChat()
        }
        self.note("finished")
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
        }
    }

    private func captureWhole(_ name: String) {
        self.capture(name)
        var previous = self.app.debugDescription
        for page in 1 ... 5 {
            self.app.swipeUp()
            let current = self.app.debugDescription
            if current == previous {
                break
            }
            previous = current
            self.capture(name + "-\(page)")
        }
        for _ in 0 ..< 6 {
            self.app.swipeDown()
        }
    }

    private func element(_ label: String) -> XCUIElement {
        return self.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + ",")).firstMatch
    }

    @discardableResult
    private func tap(_ label: String, scrolls: Int = 5) -> Bool {
        let target = self.element(label)
        let _ = target.waitForExistence(timeout: 4.0)
        for _ in 0 ... scrolls {
            if target.exists && target.isHittable {
                target.tap()
                sleep(1)
                return true
            }
            self.app.swipeUp()
        }
        self.note("MISSING " + label + " in " + self.prefix)
        return false
    }

    private func back() {
        let button = self.element(self.word("back"))
        if button.exists && button.isHittable {
            button.tap()
        } else {
            let start = self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        }
        sleep(1)
    }

    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0 ..< 3 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 2.0) else {
                return
            }
            let button = alert.buttons.element(boundBy: 0)
            guard button.exists else {
                return
            }
            button.tap()
        }
    }

    private func signIn() {
        self.prefix = "auth"
        let start = self.app.buttons["Auth.Welcome.StartButton"]
        guard start.waitForExistence(timeout: 30.0) else {
            self.capture("no-welcome")
            return
        }
        self.capture("welcome")
        start.tap()
        let code = self.app.textFields["Auth.PhoneEntry.CountryCodeField"]
        guard code.waitForExistence(timeout: 15.0) else {
            self.capture("no-phone")
            return
        }
        code.tap()
        for _ in 0 ..< 6 {
            code.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        code.typeText("999")
        let phone = self.app.textFields["Auth.PhoneEntry.PhoneNumberField"]
        phone.tap()
        phone.typeText("662" + String(format: "%04d", Int.random(in: 1000 ... 9999)))
        self.capture("phone")
        self.app.buttons["Auth.PhoneEntry.ContinueButton"].tap()
        let confirm = self.app.buttons["Auth.PhoneConfirm.ContinueButton"]
        if confirm.waitForExistence(timeout: 8.0) {
            confirm.tap()
        }
        let codeField = self.app.textFields["Auth.CodeEntry.CodeField"]
        guard codeField.waitForExistence(timeout: 30.0) else {
            self.capture("no-code")
            return
        }
        codeField.typeText("22222")
        let name = self.app.textFields["Auth.SetName.FirstNameField"]
        if name.waitForExistence(timeout: 20.0) {
            name.tap()
            name.typeText("Yoru")
            self.capture("name")
            self.app.buttons["Auth.SetName.ContinueButton"].tap()
        }
        sleep(8)
        self.dismissSystemAlerts()
        self.capture("signed-in")
    }

    private func openLink(_ link: String) {
        if #available(iOS 16.4, *), let url = URL(string: link) {
            self.app.open(url)
        }
    }

    private func openSettings() {
        self.openLink("tg://settings")
        sleep(3)
        self.dismissSystemAlerts()
    }

    private func openYoru() -> Bool {
        self.openSettings()
        return self.tap("Yoru")
    }

    private func walkSettings(deep: Bool) {
        self.openSettings()
        self.captureWhole("settings")
        guard self.openYoru() else {
            self.capture("no-yoru")
            return
        }
        self.capture("yoru")
        for key in ["ghost", "saving", "media", "filters", "appearance", "plugins", "general", "more"] {
            guard self.tap(self.word(key)) else {
                self.capture("missing-" + key)
                continue
            }
            self.captureWhole(key)
            if deep {
                self.walkInside(key)
            }
            self.back()
        }
    }

    private func walkInside(_ key: String) {
        switch key {
        case "ghost":
            if self.tap(self.word("silent")) {
                self.capture("ghost-choice")
                self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
                sleep(1)
            }
        case "filters":
            for (name, title) in [("filters-new", "add"), ("filters-shadow", "shadow")] {
                if self.tap(self.word(title)) {
                    self.capture(name)
                    self.back()
                }
            }
        case "appearance":
            if self.tap(self.word("pinned")) {
                self.capture("appearance-pinned")
                self.back()
            }
        case "plugins":
            if self.tap(self.word("example")) {
                self.capture("plugins-install")
                self.tap(self.word("install"), scrolls: 0)
                sleep(1)
                self.capture("plugins-installed")
                if self.tap(self.word("calculator")) {
                    self.captureWhole("plugins-page")
                    self.back()
                }
            }
        case "general":
            if self.tap(self.word("quality")) {
                self.capture("general-choice")
                self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
                sleep(1)
            }
        default:
            break
        }
    }

    private func walkChat() {
        self.openSettings()
        guard self.tap(self.word("saved")) else {
            self.capture("no-saved")
            return
        }
        sleep(1)
        self.capture("chat")
        let input = self.app.textViews.firstMatch
        guard input.waitForExistence(timeout: 5.0) else {
            self.capture("no-input")
            return
        }
        input.tap()
        input.typeText("Yoru test message https://x.com/a/status/1")
        self.capture("chat-typing")
        self.tap(self.word("send"), scrolls: 0)
        sleep(3)
        self.capture("chat-sent")
        let message = self.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Yoru test message")).firstMatch
        for (name, action) in [("details", "details"), ("shot", "shot")] {
            guard message.exists else {
                self.capture("no-message")
                break
            }
            message.press(forDuration: 1.2)
            sleep(1)
            self.capture("menu-" + name)
            if self.tap("Yoru", scrolls: 0) {
                self.capture("menu-yoru-" + name)
                if self.tap(self.word(action), scrolls: 0) {
                    sleep(3)
                    self.capture("message-" + name)
                    let done = self.app.navigationBars.buttons.element(boundBy: name == "shot" ? 0 : self.app.navigationBars.buttons.count - 1)
                    if done.exists {
                        done.tap()
                    }
                    sleep(1)
                }
            } else {
                self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
                sleep(1)
            }
        }
        self.back()
    }

    private func switchToRussian() -> Bool {
        self.openLink("tg://settings/language")
        sleep(4)
        self.prefix = "language"
        self.capture("list")
        guard self.tap("Русский", scrolls: 12) || self.tap("Russian", scrolls: 12) else {
            return false
        }
        sleep(6)
        self.capture("after")
        return true
    }
}
