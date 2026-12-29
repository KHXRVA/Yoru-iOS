import Foundation

private func yoruIsCombining(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x0300 ... 0x036f, 0x0483 ... 0x0489, 0x1ab0 ... 0x1aff, 0x1dc0 ... 0x1dff, 0x20d0 ... 0x20ff, 0xfe20 ... 0xfe2f:
        return scalar.value != 0x20e3
    default:
        return false
    }
}

public struct YoruCleanText {
    public let text: String
    private let offsets: [Int]

    public init?(_ text: String) {
        var longest = 0
        var current = 0
        for scalar in text.unicodeScalars {
            current = yoruIsCombining(scalar) ? current + 1 : 0
            longest = max(longest, current)
        }
        if longest < 3 {
            return nil
        }
        let scalars = Array(text.unicodeScalars)
        var result = String.UnicodeScalarView()
        var offsets: [Int] = []
        var length = 0
        var index = 0
        while index < scalars.count {
            var end = index
            while end < scalars.count && yoruIsCombining(scalars[end]) {
                end += 1
            }
            if end - index >= 3 {
                for marked in scalars[index ..< end] {
                    for _ in 0 ..< UTF16.width(marked) {
                        offsets.append(length)
                    }
                }
                index = end
                continue
            }
            let upper = max(end, index + 1)
            for scalar in scalars[index ..< upper] {
                for _ in 0 ..< UTF16.width(scalar) {
                    offsets.append(length)
                    length += 1
                }
                result.append(scalar)
            }
            index = upper
        }
        offsets.append(length)
        self.text = String(result)
        self.offsets = offsets
    }

    public func offset(_ value: Int) -> Int {
        return self.offsets[min(max(value, 0), self.offsets.count - 1)]
    }
}
