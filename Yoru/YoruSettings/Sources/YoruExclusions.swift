import Foundation

public final class YoruExclusions: @unchecked Sendable {
    public static let shared = YoruExclusions()

    public enum Kind: String, CaseIterable {
        case read
        case typing
        case saving
    }

    public enum Mode: Int, CaseIterable {
        case `default` = 0
        case never = 1
        case always = 2
    }

    private let store = YoruSettingsStore.shared

    private init() {
    }

    private func key(_ kind: Kind) -> String {
        return "yoru.exclusions.\(kind.rawValue)"
    }

    public func hasAny(_ kind: Kind) -> Bool {
        return !self.store.intDictionary(self.key(kind)).isEmpty
    }

    public func mode(_ kind: Kind, peerId: Int64) -> Mode {
        guard let rawValue = self.store.intDictionary(self.key(kind))[String(peerId)] else {
            return .default
        }
        return Mode(rawValue: rawValue) ?? .default
    }

    public func setMode(_ mode: Mode, kind: Kind, peerId: Int64) {
        var entries = self.store.intDictionary(self.key(kind))
        if mode == .default {
            entries.removeValue(forKey: String(peerId))
        } else {
            entries[String(peerId)] = mode.rawValue
        }
        self.store.setIntDictionary(entries, self.key(kind))
    }

    public func isGhostExcluded(peerId: Int64) -> Bool {
        return self.mode(.read, peerId: peerId) == .always && self.mode(.typing, peerId: peerId) == .always
    }

    public func setGhostExcluded(_ value: Bool, peerId: Int64) {
        self.setMode(value ? .always : .default, kind: .read, peerId: peerId)
        self.setMode(value ? .always : .default, kind: .typing, peerId: peerId)
    }
}
