import Foundation

public final class YoruPeople: @unchecked Sendable {
    public static let shared = YoruPeople()

    public enum Role {
        case developer
        case supporter
    }

    public static let didChangeNotification = Notification.Name("YoruPeopleDidChange")

    private let store = YoruSettingsStore.shared
    private let key = "yoru.people"
    private let lock = NSLock()
    private var developers: Set<String> = []
    private var supporters: Set<String> = []

    private init() {
        let _ = self.apply(self.store.string(self.key))
    }

    private func apply(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8), let values = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return false
        }
        let ids: (String) -> Set<String> = { name in
            return Set((values[name] as? [Any] ?? []).map { "\($0)".trimmingCharacters(in: .whitespaces) })
        }
        self.lock.lock()
        self.developers = ids("developers")
        self.supporters = ids("supporters")
        self.lock.unlock()
        return true
    }

    public func update(_ text: String) {
        if text == self.store.string(self.key) || !self.apply(text) {
            return
        }
        self.store.setSilently(text, self.key)
        NotificationCenter.default.post(name: YoruPeople.didChangeNotification, object: nil)
    }

    public func role(id: String) -> Role? {
        self.lock.lock()
        defer { self.lock.unlock() }
        if self.developers.contains(id) {
            return .developer
        }
        return self.supporters.contains(id) ? .supporter : nil
    }
}
