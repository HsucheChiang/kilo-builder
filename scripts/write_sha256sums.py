#!/usr/bin/env python3
"""Write dist/SHA256SUMS.txt for release archives and split transport parts.

Usage:
    python scripts/write_sha256sums.py [dist-directory]

The helper splits `kilo-kit-win-64.zip` into two 1900 MiB transport parts when
the archive exceeds 2 GiB, removes stale parts when it does not, and writes an
ASCII file with LF line endings. Build scripts call it after creating zips.
"""

import glob
import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPLIT_THRESHOLD = 2 * 1024 * 1024 * 1024
SPLIT_CHUNK = 1900 * 1024 * 1024


def split_windows_archive(dist):
    archive = os.path.join(dist, "kilo-kit-win-64.zip")
    parts = [archive + ".001", archive + ".002"]
    for part in parts:
        if os.path.exists(part):
            os.remove(part)
    if not os.path.isfile(archive) or os.path.getsize(archive) <= SPLIT_THRESHOLD:
        return
    with open(archive, "rb") as source:
        first = source.read(SPLIT_CHUNK)
        with open(parts[0], "wb") as handle:
            handle.write(first)
        with open(parts[1], "wb") as handle:
            for chunk in iter(lambda: source.read(1024 * 1024), b""):
                handle.write(chunk)
    print("split %s into .001 and .002" % os.path.basename(archive))


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main():
    if "--help" in sys.argv or "-h" in sys.argv:
        print(__doc__.strip())
        return 0
    dist = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "dist")
    if not os.path.isdir(dist):
        print("dist directory not found: %s" % dist, file=sys.stderr)
        return 1
    split_windows_archive(dist)
    archives = sorted(glob.glob(os.path.join(dist, "kilo-kit-*.zip")))
    parts = sorted(
        glob.glob(os.path.join(dist, "kilo-kit-*.zip.001"))
        + glob.glob(os.path.join(dist, "kilo-kit-*.zip.002"))
    )
    files = archives + parts
    if not files:
        print("no release archives found in %s" % dist, file=sys.stderr)
        return 1
    lines = []
    for path in files:
        lines.append("%s  %s" % (sha256(path), os.path.basename(path)))
    output = os.path.join(dist, "SHA256SUMS.txt")
    with open(output, "w", encoding="ascii", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")
    print("wrote %s (%d entries)" % (output, len(lines)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
