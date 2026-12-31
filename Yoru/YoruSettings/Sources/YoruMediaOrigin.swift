import Foundation

private let yoruOriginScanLimit = 256 * 1024
private let yoruOriginBoxLimit = 4096

private let yoruLumaTable: [Int] = [
    16, 11, 12, 14, 12, 10, 16, 14, 13, 14, 18, 17, 16, 19, 24, 40,
    26, 24, 22, 22, 24, 49, 35, 37, 29, 40, 58, 51, 61, 60, 57, 51,
    56, 55, 64, 72, 92, 78, 64, 68, 87, 69, 55, 56, 80, 109, 81, 87,
    95, 98, 103, 104, 103, 62, 77, 113, 121, 112, 100, 120, 92, 101, 103, 99,
]

private struct YoruBytes {
    let data: Data

    init(_ data: Data) {
        self.data = data.startIndex == 0 ? data : Data(data)
    }

    var count: Int {
        return self.data.count
    }

    func has(_ at: Int, _ size: Int) -> Bool {
        return at >= 0 && size >= 0 && size <= self.data.count && at <= self.data.count - size
    }

    func u8(_ at: Int) -> Int {
        return self.has(at, 1) ? Int(self.data[at]) : 0
    }

    func u16(_ at: Int) -> Int {
        return (self.u8(at) << 8) | self.u8(at + 1)
    }

    func u32(_ at: Int) -> Int {
        return (self.u16(at) << 16) | self.u16(at + 2)
    }

    func little32(_ at: Int) -> Int {
        return self.u8(at) | (self.u8(at + 1) << 8) | (self.u8(at + 2) << 16) | (self.u8(at + 3) << 24)
    }

    func part(_ at: Int, _ size: Int) -> Data {
        return self.has(at, size) ? Data(self.data[at ..< at + size]) : Data()
    }

    func latin(_ at: Int, _ size: Int) -> String {
        return String(data: self.part(at, size), encoding: .isoLatin1) ?? ""
    }

    func starts(_ at: Int, _ prefix: String) -> Bool {
        return self.has(at, prefix.utf8.count) && self.part(at, prefix.utf8.count) == Data(prefix.utf8)
    }
}

private struct YoruColorProfile {
    var length = 0
    var version = 0
    var year = 0
    var description = ""
}

private func yoruProfileDescription(_ bytes: YoruBytes, _ profile: Int) -> String {
    for index in 0 ..< min(bytes.u32(profile + 128), 64) {
        let entry = profile + 132 + index * 12
        guard bytes.has(entry, 12) else {
            return ""
        }
        guard bytes.starts(entry, "desc") else {
            continue
        }
        let offset = profile + bytes.u32(entry + 4)
        let size = bytes.u32(entry + 8)
        guard size >= 12, bytes.has(offset, size) else {
            return ""
        }
        if bytes.starts(offset, "desc") {
            let length = min(bytes.u32(offset + 8) - 1, size - 12)
            return length > 0 ? bytes.latin(offset + 12, length) : ""
        }
        if bytes.starts(offset, "mluc") {
            let length = min(bytes.u32(offset + 20), 512)
            let text = offset + bytes.u32(offset + 24)
            guard text + length <= offset + size else {
                return ""
            }
            return String(data: bytes.part(text, length), encoding: .utf16BigEndian) ?? ""
        }
        return ""
    }
    return ""
}

private func yoruStandardQuality(_ bytes: YoruBytes, _ at: Int) -> Int {
    for quality in stride(from: 100, to: 0, by: -1) {
        let scale = quality < 50 ? 5000 / quality : 200 - quality * 2
        let matches = yoruLumaTable.indices.allSatisfy { index in
            return bytes.u8(at + index) == min(255, max(1, (yoruLumaTable[index] * scale + 50) / 100))
        }
        if matches {
            return quality
        }
    }
    return -1
}

private func yoruPhotoPlatform(units: Int, density: Int, quality: Int, profile: YoruColorProfile) -> String? {
    let isSkia = (profile.version == 0x0430 && profile.year == 2016) || profile.description.hasPrefix("Google/Skia/")
    switch units {
    case ..<0:
        return nil
    case 0:
        if density != 1 {
            return nil
        }
        if isSkia {
            return "Android"
        }
        if profile.length != 0 {
            return nil
        }
        return quality == 72 ? "iOS" : (quality == 75 ? "macOS" : nil)
    default:
        if units == 1 && density == 72 {
            if isSkia {
                return "Android"
            }
            if profile.version == 0x0240 {
                return "macOS"
            }
            return profile.version == 0x0440 && profile.length == 480 ? "Desktop" : nil
        }
        return profile.version == 0x0240 ? "macOS" : "Desktop"
    }
}

public func yoruPhotoOrigin(_ data: Data) -> String? {
    let bytes = YoruBytes(data.prefix(yoruOriginScanLimit))
    guard bytes.u16(0) == 0xffd8 else {
        return nil
    }
    var units = -1
    var density = 0
    var quality = -1
    var hasTable = false
    var profile = YoruColorProfile()
    var at = 2
    while at + 4 <= bytes.count {
        let marker = bytes.u8(at + 1)
        if bytes.u8(at) != 0xff || marker == 0xd9 || marker == 0xda {
            break
        }
        if marker == 0xff {
            at += 1
            continue
        }
        if marker == 0x01 || (0xd0 ... 0xd7).contains(marker) {
            at += 2
            continue
        }
        let size = bytes.u16(at + 2) - 2
        let start = at + 4
        guard size >= 0, bytes.has(start, size) else {
            break
        }
        if marker == 0xe0 && size >= 14 && bytes.starts(start, "JFIF") {
            units = bytes.u8(start + 7)
            density = bytes.u16(start + 8)
        } else if marker == 0xe2 && profile.length == 0 && size >= 50 && bytes.starts(start, "ICC_PROFILE") {
            let segment = YoruBytes(bytes.part(start, size))
            profile = YoruColorProfile(length: segment.u32(14), version: segment.u16(22), year: segment.u16(38), description: yoruProfileDescription(segment, 14))
        } else if marker == 0xdb {
            var offset = 0
            while offset < size {
                let precision = bytes.u8(start + offset) >> 4
                let length = precision == 0 ? 64 : 128
                if offset + 1 + length > size {
                    break
                }
                if !hasTable && precision == 0 && bytes.u8(start + offset) & 0x0f == 0 {
                    hasTable = true
                    quality = yoruStandardQuality(bytes, start + offset + 1)
                }
                offset += 1 + length
            }
        }
        at = start + size
    }
    return yoruPhotoPlatform(units: units, density: density, quality: quality, profile: profile)
}

private func yoruIsFFmpeg(_ encoder: String) -> Bool {
    return encoder.range(of: "^Lavf[0-9]+\\.[0-9]+\\.[0-9]+$", options: .regularExpression) != nil
}

public func yoruVoiceOrigin(_ data: Data) -> String? {
    let bytes = YoruBytes(data.prefix(yoruOriginScanLimit))
    let known = ["libopus unknown-fixed": "Android", "libopus 1.5.1": "iOS", "libopus 1.3.1-fixed": "macOS", "libopus unknown": "Telegram X", "tweb": "Web K", "telegram-web-a": "Web A"]
    var packet = Data()
    var isFirst = true
    var at = 0
    while bytes.starts(at, "OggS") {
        let segments = bytes.u8(at + 26)
        var body = at + 27 + segments
        for index in 0 ..< segments {
            let size = bytes.u8(at + 27 + index)
            guard bytes.has(body, size) else {
                return nil
            }
            packet.append(bytes.part(body, size))
            body += size
            if size == 255 {
                continue
            }
            let content = YoruBytes(packet)
            if isFirst {
                guard content.starts(0, "OpusHead") else {
                    return nil
                }
                isFirst = false
                packet = Data()
                continue
            }
            let length = content.little32(8)
            guard content.starts(0, "OpusTags"), content.has(12, length), let vendor = String(data: content.part(12, length), encoding: .utf8) else {
                return nil
            }
            return known[vendor] ?? (yoruIsFFmpeg(vendor) ? "Desktop" : nil)
        }
        at = body
    }
    return nil
}

private struct YoruMovieTrack {
    var type = ""
    var name = ""
    var language: String?
}

private struct YoruMovie {
    var major = ""
    var minor = 0
    var brands: [String] = []
    var tracks: [String: YoruMovieTrack] = [:]
    var encoder: String?
    var isFragmented = false
    var boxCount = 0

    mutating func read(_ bytes: YoruBytes, from start: Int, to end: Int, parent: String, track: inout YoruMovieTrack) -> Bool {
        var at = start
        while at < end {
            self.boxCount += 1
            guard self.boxCount <= yoruOriginBoxLimit, end - at >= 8 else {
                return false
            }
            let type = bytes.latin(at + 4, 4)
            var size = bytes.u32(at)
            var header = 8
            if size == 1 {
                guard end - at >= 16, bytes.u32(at + 8) == 0 else {
                    return false
                }
                size = bytes.u32(at + 12)
                header = 16
            } else if size == 0 {
                size = end - at
            }
            guard size >= header, size <= end - at else {
                return false
            }
            let from = at + header
            let payload = size - header
            at += size
            switch (parent, type) {
            case ("", "ftyp"):
                guard self.major.isEmpty, payload >= 8, payload <= 256, payload % 4 == 0 else {
                    return false
                }
                self.major = bytes.latin(from, 4)
                self.minor = bytes.u32(from + 4)
                self.brands = stride(from: from + 8, to: at, by: 4).map { bytes.latin($0, 4) }
            case ("moov", "trak"):
                var next = YoruMovieTrack()
                guard self.read(bytes, from: from, to: at, parent: type, track: &next) else {
                    return false
                }
                if next.type == "vide" || next.type == "soun" {
                    guard self.tracks[next.type] == nil else {
                        return false
                    }
                    self.tracks[next.type] = next
                }
            case ("", "moov"), ("trak", "mdia"), ("moov", "udta"), ("meta", "ilst"), ("ilst", "\u{A9}too"):
                guard self.read(bytes, from: from, to: at, parent: type, track: &track) else {
                    return false
                }
            case ("udta", "meta"), ("moov", "meta"):
                guard payload >= 4, bytes.u32(from) == 0, self.read(bytes, from: from + 4, to: at, parent: type, track: &track) else {
                    return false
                }
            case ("mdia", "hdlr"):
                guard track.type.isEmpty, payload >= 24, payload <= 256, bytes.u32(from) == 0 else {
                    return false
                }
                track.type = bytes.latin(from + 8, 4)
                track.name = bytes.latin(from + 24, payload - 24).components(separatedBy: "\0").first ?? ""
            case ("mdia", "mdhd"):
                let version = bytes.u32(from)
                let offset = version == 0 ? 20 : 32
                guard track.language == nil, version == 0 || version == 0x01000000, payload >= offset + 4 else {
                    return false
                }
                let code = bytes.u16(from + offset)
                track.language = String(decoding: [10, 5, 0].map { UInt8(((code >> $0) & 31) + 96) }, as: UTF8.self)
            case ("\u{A9}too", "data"):
                guard self.encoder == nil, payload >= 8, payload <= 1024, bytes.u32(from) == 1 else {
                    return false
                }
                self.encoder = String(data: bytes.part(from + 8, payload - 8), encoding: .utf8) ?? ""
            case (_, "mvex"), (_, "moof"):
                self.isFragmented = true
            default:
                break
            }
        }
        return true
    }

    func matches(video: String, audio: String, language: String) -> Bool {
        return self.tracks["vide"]?.name == video && self.tracks["soun"]?.name == audio && self.tracks.values.allSatisfy { $0.language == language }
    }
}

public func yoruRoundVideoOrigin(_ data: Data) -> String? {
    let bytes = YoruBytes(data)
    var movie = YoruMovie()
    var track = YoruMovieTrack()
    guard movie.read(bytes, from: 0, to: bytes.count, parent: "", track: &track), !movie.isFragmented, movie.tracks.count == 2 else {
        return nil
    }
    if movie.major == "isom" && movie.minor == 512 && movie.brands.count == 4 && Set(movie.brands) == ["isom", "iso2", "avc1", "mp41"] {
        if movie.encoder == nil && movie.matches(video: "VideoHandle", audio: "SoundHandle", language: "eng") {
            return "Android"
        }
        if let encoder = movie.encoder, yoruIsFFmpeg(encoder), movie.matches(video: "VideoHandler", audio: "SoundHandler", language: "und") {
            return "Desktop"
        }
    }
    if movie.encoder == nil && movie.major == "mp42" && movie.minor == 1 && movie.brands.count == 3 && Set(movie.brands) == ["isom", "mp41", "mp42"] && movie.matches(video: "Core Media Video", audio: "Core Media Audio", language: "und") {
        return "iOS"
    }
    return nil
}
