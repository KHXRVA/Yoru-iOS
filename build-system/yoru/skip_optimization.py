import os
import re
import sys

FAILED = re.compile(r"(?:Compiling|Generating derived files for) Swift module (//\S+?:\S+) failed")
CRASH = ("fatal error encountered during compilation", "Stack dump:", "PLEASE submit a bug report")


def crashed_modules(log):
    found = []
    for block in re.split(r"(?m)^(?=ERROR: )", log):
        match = FAILED.search(block.split("\n", 1)[0])
        if match and any(text in block for text in CRASH) and match.group(1) not in found:
            found.append(match.group(1))
    return found


def skip_optimization(root, label):
    package, name = label[2:].split(":")
    path = os.path.join(root, *package.split("/"), "BUILD")
    with open(path, encoding="utf-8", newline="") as file:
        text = file.read()
    for rule in re.finditer(r"(?ms)^swift_library\(\n.*?^\)", text):
        body = rule.group(0)
        head = re.search(r'(?m)^    name = "%s",\n' % re.escape(name), body)
        if not head:
            continue
        if '"-Onone"' in body:
            return False
        flags = re.search(r"(?m)^    copts = \[", body)
        if flags:
            changed = body[:flags.end()] + '"-Onone", ' + body[flags.end():]
        elif "copts" in body:
            return False
        else:
            changed = body[:head.end()] + '    copts = ["-Onone"],\n' + body[head.end():]
        with open(path, "w", encoding="utf-8", newline="") as file:
            file.write(text[:rule.start()] + changed + text[rule.end():])
        return True
    return False


def main():
    with open(sys.argv[1], encoding="utf-8", errors="replace") as file:
        modules = crashed_modules(file.read())
    changed = [label for label in modules if skip_optimization(sys.argv[2], label)]
    for label in changed:
        print("::notice::Built without optimization because the compiler crashed: " + label)
    return 0 if changed else 1


if __name__ == "__main__":
    sys.exit(main())
