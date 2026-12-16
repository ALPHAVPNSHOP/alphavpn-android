#!/usr/bin/env python3
"""Strip every ABI except arm64-v8a from an AAR.

libv2ray.aar and hev-socks5-tunnel.aar ship three copies of their native libraries (about 35 MB
each for libgojni.so). Release builds target arm64 only, and `ndk.abiFilters` in defaultConfig does
not filter native libraries coming from a local AAR, so the unused copies are removed here before
Gradle packages them.

    python3 ci/trim_aar.py path/to/libv2ray.aar [arm64-v8a,armeabi-v7a]
"""
import shutil
import sys
import zipfile
from pathlib import Path

DEFAULT_ABIS = ("arm64-v8a",)


def trim(path: Path, abis: tuple[str, ...]) -> None:
    tmp = path.with_name(path.name + ".tmp")
    dropped = 0
    with zipfile.ZipFile(path) as source, zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as target:
        for item in source.infolist():
            if item.filename.startswith("jni/") and item.filename.split("/")[1] not in abis:
                dropped += 1
                continue
            target.writestr(item, source.read(item))
    if not dropped:
        tmp.unlink()
        print("%s: already limited to %s" % (path.name, ",".join(abis)))
        return
    shutil.move(tmp, path)
    print("%s: dropped %d foreign ABI entries" % (path.name, dropped))


def main() -> int:
    if len(sys.argv) not in (2, 3):
        raise SystemExit(__doc__)
    abis = tuple(a for a in (sys.argv[2].split(",") if len(sys.argv) == 3 else DEFAULT_ABIS) if a)
    trim(Path(sys.argv[1]), abis)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
