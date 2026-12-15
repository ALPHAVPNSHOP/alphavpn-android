#!/usr/bin/env python3
"""Strip every ABI except arm64-v8a from an AAR.

libv2ray.aar and hev-socks5-tunnel.aar ship three copies of their native libraries (about 35 MB
each for libgojni.so). Release builds target arm64 only, and `ndk.abiFilters` in defaultConfig does
not filter native libraries coming from a local AAR, so the unused copies are removed here before
Gradle packages them.

    python3 ci/trim_aar.py path/to/libv2ray.aar
"""
import shutil
import sys
import zipfile
from pathlib import Path

KEEP = "jni/arm64-v8a/"


def trim(path: Path) -> None:
    tmp = path.with_name(path.name + ".tmp")
    dropped = 0
    with zipfile.ZipFile(path) as source, zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as target:
        for item in source.infolist():
            if item.filename.startswith("jni/") and not item.filename.startswith(KEEP):
                dropped += 1
                continue
            target.writestr(item, source.read(item))
    if not dropped:
        tmp.unlink()
        print("%s: already arm64-v8a only" % path.name)
        return
    shutil.move(tmp, path)
    print("%s: dropped %d foreign ABI entries" % (path.name, dropped))


def main() -> int:
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    trim(Path(sys.argv[1]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
