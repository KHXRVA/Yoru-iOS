import Foundation

public let FALLBACK_BASE_BUNDLE_ID: String = "app.swiftgram.ios"

public func sgBaseBundleIdentifier() -> String {
    let baseBundleId: String
    if let bundleId: String = Bundle.main.bundleIdentifier {
        if Bundle.main.bundlePath.hasSuffix(".appex") {
            if let lastDotRange: Range<String.Index> = bundleId.range(of: ".", options: [.backwards]) {
                baseBundleId = String(bundleId[..<lastDotRange.lowerBound])
            } else {
                baseBundleId = FALLBACK_BASE_BUNDLE_ID
            }
        } else {
            baseBundleId = bundleId
        }
    } else {
        baseBundleId = FALLBACK_BASE_BUNDLE_ID
    }
    return baseBundleId
}

public func sgAppGroupIdentifier() -> String {
    let result: String = "group.\(sgBaseBundleIdentifier())"
    
    #if DEBUG
    print("APP_GROUP_IDENTIFIER: \(result)")
    #endif
    
    return result
}

private let yoruAppGroupContainer: URL? = {
    #if canImport(Darwin)
    return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.\(sgBaseBundleIdentifier())")
    #else
    return nil
    #endif
}()

public var yoruHasAppGroup: Bool {
    return yoruAppGroupContainer != nil
}

public func yoruAppGroupUrl() -> URL? {
    if let container = yoruAppGroupContainer {
        return container
    }
    guard !Bundle.main.bundlePath.hasSuffix(".appex"), let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
        return nil
    }
    var url = base.appendingPathComponent("YoruData", isDirectory: true)
    guard (try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)) != nil else {
        return nil
    }
    #if canImport(Darwin)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? url.setResourceValues(values)
    #endif
    return url
}

public func yoruSharedDefaults() -> UserDefaults {
    if yoruHasAppGroup, let defaults = UserDefaults(suiteName: "group.\(sgBaseBundleIdentifier())") {
        return defaults
    }
    return .standard
}
