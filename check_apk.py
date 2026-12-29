#!/usr/bin/env python3
"""Read the facts that decide whether an APK is the build we meant to ship.

An APK's AndroidManifest.xml is binary XML: the attribute *names* live in a string pool but
the values are typed ints, so `strings` and `grep` cannot see them. This walks the chunks and
prints the ones that have actually gone wrong here:

  screenOrientation   the game is drawn for a portrait phone (the overlay's design rectangle is
                      390x844), and Android's default is landscape. The build at bd1b896 shipped
                      with data=0, landscape, which squeezes the seven action buttons and the
                      stick into a 180 px column in the middle of the screen.
  versionCode/Name    whether the artifact is the build you think it is.
  minSdk/targetSdk    whether a phone that should run it can install it.

Usage: python3 check_apk.py path/to/app.apk
Exit code is 1 if the manifest says the app is not portrait.
"""
import hashlib
import struct
import sys
import zipfile

ORIENTATIONS = {
    0: "landscape",
    1: "portrait",
    2: "userLandscape",
    3: "userPortrait",
    4: "sensorLandscape",
    5: "sensorPortrait",
    6: "sensor",
    7: "fullSensor",
    8: "nosensor",
    9: "user",
    10: "fullUser",
    11: "locked",
}


def read_string_pool(d, off, size):
    count = struct.unpack_from("<I", d, off + 8)[0]
    flags = struct.unpack_from("<I", d, off + 16)[0]
    strings_start = struct.unpack_from("<I", d, off + 20)[0]
    utf8 = bool(flags & (1 << 8))
    base = off + strings_start
    pool = []
    for i in range(count):
        so = struct.unpack_from("<I", d, off + 28 + 4 * i)[0]
        p = base + so
        if utf8:
            n = struct.unpack_from("<H", d, p)[0]
            p += 2
            if n & 0x8000:
                p += 2
            length = d[p]
            p += 1
            pool.append(d[p:p + length].decode("utf-8", "replace"))
        else:
            n = struct.unpack_from("<H", d, p)[0]
            p += 2
            if n & 0x8000:
                n = ((n & 0x7FFF) << 16) | struct.unpack_from("<H", d, p)[0]
                p += 2
            pool.append(d[p:p + 2 * n].decode("utf-16-le", "replace"))
    return pool


def attributes(d, manifest, pool):
    """Every (element, attribute name, value) in the manifest."""
    found = []
    off = 8
    while off + 8 <= len(d):
        chunk_type, header_size = struct.unpack_from("<HH", d, off)
        chunk_size = struct.unpack_from("<I", d, off + 4)[0]
        if chunk_size <= 0:
            break
        if chunk_type == 0x0102:  # start element
            ext = off + header_size
            name_idx = struct.unpack_from("<I", d, ext + 4)[0]
            attr_start, attr_size, attr_count = struct.unpack_from("<HHH", d, ext + 8)
            element = pool[name_idx] if name_idx < len(pool) else "?"
            a = ext + attr_start
            for _ in range(attr_count):
                name_i, raw = struct.unpack_from("<I", d, a + 4)[0], struct.unpack_from("<I", d, a + 8)[0]
                dtype = d[a + 15]
                data = struct.unpack_from("<I", d, a + 16)[0]
                name = pool[name_i] if name_i < len(pool) else "?"
                if raw and raw < len(pool):
                    value = pool[raw]
                elif dtype == 0x10:
                    value = data
                elif dtype == 0x12:
                    value = "true" if data else "false"
                else:
                    value = data
                found.append((element, name, value))
                a += attr_size
        off += chunk_size
    return found


def main(path):
    with open(path, "rb") as f:
        raw = f.read()
    print("file       ", path)
    print("bytes      ", len(raw))
    print("sha256     ", hashlib.sha256(raw).hexdigest())
    with zipfile.ZipFile(path) as z:
        d = z.read("AndroidManifest.xml")
    off = 8
    pool = []
    while off + 8 <= len(d):
        chunk_type, header_size = struct.unpack_from("<HH", d, off)
        chunk_size = struct.unpack_from("<I", d, off + 4)[0]
        if chunk_type == 0x0001:
            pool = read_string_pool(d, off, chunk_size)
            break
        off += chunk_size
    attrs = attributes(d, d, pool)
    wanted = {}
    for element, name, value in attrs:
        if name in ("package", "versionName", "versionCode", "minSdkVersion", "targetSdkVersion",
                    "screenOrientation", "compileSdkVersion"):
            wanted.setdefault(name, value)
    orientation = wanted.get("screenOrientation")
    print("package    ", wanted.get("package"))
    print("versionName", wanted.get("versionName"), " versionCode", wanted.get("versionCode"))
    print("sdk        ", "min", wanted.get("minSdkVersion"), "target", wanted.get("targetSdkVersion"),
          "compile", wanted.get("compileSdkVersion"))
    word = ORIENTATIONS.get(orientation, str(orientation))
    print("orientation", orientation, "(%s)" % word)
    if orientation != 1:
        print("FAIL       the game is drawn for portrait; this build opens as", word)
        return 1
    print("OK         portrait, as the overlay expects")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
