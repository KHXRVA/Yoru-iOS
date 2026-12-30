import struct
import sys
import zipfile

POINTER_SECTIONS = {
    "__got", "__auth_got", "__objc_classlist", "__objc_nlclslist", "__objc_catlist", "__objc_protolist",
    "__objc_classrefs", "__objc_superrefs", "__objc_selrefs", "__objc_protorefs", "__mod_init_func",
}
STRIDES = {1: 8, 2: 4, 6: 4, 9: 8, 12: 8}


def slices(data):
    if data[:4] == b"\xcf\xfa\xed\xfe":
        yield 0
    elif data[:4] == b"\xca\xfe\xba\xbe":
        for index in range(struct.unpack_from(">I", data, 4)[0]):
            yield struct.unpack_from(">I", data, 8 + index * 20 + 8)[0]


def text(raw):
    return raw.rstrip(b"\0").decode()


def orphans(data, base):
    count = struct.unpack_from("<I", data, base + 16)[0]
    offset = base + 32
    segments, sections, fixups = [], [], None
    for _ in range(count):
        command, size = struct.unpack_from("<2I", data, offset)
        if command == 0x19:
            segment = struct.unpack_from("<16s4Q4I", data, offset + 8)
            segments.append((text(segment[0]), segment[3], segment[4]))
            for index in range(segment[7]):
                entry = struct.unpack_from("<16s16s2Q8I", data, offset + 72 + index * 80)
                sections.append((text(entry[1]), text(entry[0]), entry[4], entry[3]))
        elif command == 0x80000034:
            fixups = struct.unpack_from("<2I", data, offset + 8)
        offset += size
    if fixups is None:
        return None
    header = base + fixups[0]
    starts = header + struct.unpack_from("<I", data, header + 4)[0]
    visited = set()
    for index in range(struct.unpack_from("<I", data, starts)[0]):
        relative = struct.unpack_from("<I", data, starts + 4 + index * 4)[0]
        if relative == 0:
            continue
        table = starts + relative
        _, page_size, pointer_format, _, _, pages = struct.unpack_from("<IHHQIH", data, table)
        stride = STRIDES[pointer_format]
        authenticated = pointer_format in (1, 9, 12)
        for page in range(pages):
            start = struct.unpack_from("<H", data, table + 22 + page * 2)[0]
            if start == 0xFFFF:
                continue
            position = segments[index][1] + page * page_size + start
            while True:
                visited.add(position)
                value = struct.unpack_from("<Q", data, base + position)[0]
                following = (value >> 51) & (0x7FF if authenticated else 0xFFF)
                if following == 0:
                    break
                position += following * stride
    lost = []
    for segment, section, start, size in sections:
        if section in POINTER_SECTIONS and start != 0:
            missing = sum(1 for position in range(start, start + size - 7, 8) if position not in visited)
            if missing:
                lost.append("%s,%s: %d of %d" % (segment, section, missing, size // 8))
    return len(visited), lost


def main():
    broken = 0
    with zipfile.ZipFile(sys.argv[1]) as archive:
        for item in archive.infolist():
            if item.is_dir() or item.file_size < 4096:
                continue
            with archive.open(item) as file:
                if file.read(4) not in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
                    continue
            data = archive.read(item)
            for base in slices(data):
                result = orphans(data, base)
                name = item.filename.split("/", 2)[-1]
                if result is None:
                    print("%s: no chained fixups" % name)
                    continue
                print("%s: %d fixups%s" % (name, result[0], "" if not result[1] else ", LOST " + "; ".join(result[1])))
                broken += bool(result[1])
    if broken:
        print("error: %d binaries lost fixups, the app would crash at launch" % broken)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
