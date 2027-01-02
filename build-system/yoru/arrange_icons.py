import os
import plistlib
import subprocess
import sys
import tempfile
import zipfile

FIRST = "Icon1Torii"
LAST = "Icon9Torii"


def arrange(info):
    for key in ("CFBundleIcons", "CFBundleIcons~ipad"):
        icons = info[key]
        alternates = icons["CFBundleAlternateIcons"]
        middle = sorted(name for name in alternates if name not in (FIRST, LAST))
        names = [FIRST] + middle + [LAST]
        info[key] = {
            "CFBundleAlternateIcons": {name: alternates[name] for name in names},
            "CFBundlePrimaryIcon": icons["CFBundlePrimaryIcon"],
        }
    return info


def main():
    path = os.path.abspath(sys.argv[1])
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        plist = [name for name in names if name.count("/") == 2 and name.endswith(".app/Info.plist")][0]
        folder = plist.rsplit("/", 1)[0]
        info = plistlib.loads(archive.read(plist))
        for icon in info["CFBundleIcons"]["CFBundlePrimaryIcon"]["CFBundleIconFiles"]:
            assert any(name.startswith(f"{folder}/{icon}") for name in names), icon
        for icon in (FIRST, LAST):
            assert f"{folder}/{icon}@2x.png" in names, icon
    info = arrange(info)
    with tempfile.TemporaryDirectory() as root:
        target = os.path.join(root, *plist.split("/"))
        os.makedirs(os.path.dirname(target))
        with open(target, "wb") as file:
            plistlib.dump(info, file, fmt=plistlib.FMT_BINARY, sort_keys=False)
        subprocess.run(["zip", "-q", path, plist], cwd=root, check=True)
    with zipfile.ZipFile(path) as archive:
        assert archive.testzip() is None
        result = plistlib.loads(archive.read(plist))
        assert result == info
        order = list(result["CFBundleIcons"]["CFBundleAlternateIcons"])
        assert order[0] == FIRST and order[-1] == LAST, order
    print(info["CFBundleIdentifier"], info["CFBundleShortVersionString"], info["CFBundleVersion"], order)


main()
