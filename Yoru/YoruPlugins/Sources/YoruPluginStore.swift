import Foundation

final class YoruPluginStore: @unchecked Sendable {
    private let folder: URL
    private let lock = NSLock()
    private let defaults = UserDefaults.standard

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        self.folder = base.appendingPathComponent("yoru-plugins", isDirectory: true)
    }

    private func url(_ id: String) -> URL {
        return self.folder.appendingPathComponent(id + ".js")
    }

    func sources() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: self.folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "js" }.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    func source(id: String) -> String? {
        return try? String(contentsOf: self.url(id), encoding: .utf8)
    }

    func save(source: String, id: String) -> Bool {
        do {
            try FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
            try source.write(to: self.url(id), atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
    }

    func remove(id: String) {
        try? FileManager.default.removeItem(at: self.url(id))
        self.defaults.removeObject(forKey: self.enabledKey(id))
        self.defaults.removeObject(forKey: self.valuesKey(id))
    }

    private func enabledKey(_ id: String) -> String {
        return "yoru.plugin.enabled.\(id)"
    }

    private func valuesKey(_ id: String) -> String {
        return "yoru.plugin.values.\(id)"
    }

    func isEnabled(_ id: String) -> Bool {
        return self.defaults.bool(forKey: self.enabledKey(id))
    }

    func setEnabled(_ value: Bool, _ id: String) {
        self.defaults.set(value, forKey: self.enabledKey(id))
    }

    func values(id: String) -> String {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.defaults.string(forKey: self.valuesKey(id)) ?? "{}"
    }

    func setValues(_ value: String, id: String) {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.defaults.set(value, forKey: self.valuesKey(id))
    }

    func setValue(_ value: Any, id: String, key: String) {
        var values: [String: Any] = [:]
        if let data = self.values(id: id).data(using: .utf8), let current = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            values = current
        }
        values[key] = value
        if let data = try? JSONSerialization.data(withJSONObject: values), let text = String(data: data, encoding: .utf8) {
            self.setValues(text, id: id)
        }
    }
}
