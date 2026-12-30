import Foundation

private func yoruIsDiacritic(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x0300 ... 0x036f, 0x0483 ... 0x0489, 0x1ab0 ... 0x1aff, 0x1dc0 ... 0x1dff, 0x20d0 ... 0x20ff, 0xfe20 ... 0xfe2f:
        return scalar.value != 0x20e3
    default:
        return false
    }
}

private func yoruIsMark(_ scalar: Unicode.Scalar) -> Bool {
    if scalar.value < 0x0300 || scalar.value == 0x20e3 {
        return false
    }
    switch scalar.properties.generalCategory {
    case .nonspacingMark, .enclosingMark:
        return true
    default:
        return false
    }
}

private func yoruIsZalgo(_ marks: ArraySlice<Unicode.Scalar>) -> Bool {
    return marks.count >= (marks.allSatisfy(yoruIsDiacritic) ? 3 : 6)
}

private func yoruIsDirectionControl(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x202a ... 0x202e, 0x2066 ... 0x2069, 0x200e, 0x200f, 0x061c:
        return true
    default:
        return false
    }
}

public func yoruCleanTitle(_ title: String) -> String {
    if title.utf8.allSatisfy({ $0 < 0x80 }) || !YoruFlag.filterZalgo.isOn {
        return title
    }
    var scalars = String.UnicodeScalarView()
    scalars.append(contentsOf: title.unicodeScalars.filter { !yoruIsDirectionControl($0) })
    let text = String(scalars)
    let result = YoruCleanText(text)?.text ?? text
    return result.isEmpty ? "\u{2060}" : result
}

public func yoruCleanName(_ name: String?) -> String? {
    return name.map(yoruCleanTitle)
}

public struct YoruCleanText {
    public let text: String
    private let offsets: [Int]

    public init?(_ text: String) {
        if !text.unicodeScalars.contains(where: yoruIsMark) {
            return nil
        }
        let scalars = Array(text.unicodeScalars)
        var result = String.UnicodeScalarView()
        var offsets: [Int] = []
        var length = 0
        var index = 0
        var isChanged = false
        while index < scalars.count {
            var end = index
            while end < scalars.count && yoruIsMark(scalars[end]) {
                end += 1
            }
            if yoruIsZalgo(scalars[index ..< end]) {
                for marked in scalars[index ..< end] {
                    for _ in 0 ..< UTF16.width(marked) {
                        offsets.append(length)
                    }
                }
                index = end
                isChanged = true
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
        if !isChanged {
            return nil
        }
        offsets.append(length)
        self.text = String(result)
        self.offsets = offsets
    }

    public func offset(_ value: Int) -> Int {
        return self.offsets[min(max(value, 0), self.offsets.count - 1)]
    }
}
