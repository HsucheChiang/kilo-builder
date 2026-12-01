#!/usr/bin/env python3
"""Verify that every packed conda/PyPI artifact has a license record.

The release packs contain self-extracting base64 tar archives. Each conda
package is checked against the license metadata in licenses/pixi.lock, and each
wheel is checked against licenses/pypi-packages-manifest.txt plus the wheel's
own license files and metadata. Proprietary MKL archives are rejected.

Usage:
    python scripts/verify_licenses.py
    python scripts/verify_licenses.py --write-pypi-manifest
"""

import base64
import io
import os
import re
import sys
import tarfile
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACK_DIR = os.path.join(ROOT, "kilo-kit", "packs")
LICENSE_DIR = os.path.join(ROOT, "kilo-kit", "licenses")
LOCK_PATH = os.path.join(LICENSE_DIR, "pixi.lock")
PYPI_MANIFEST = os.path.join(LICENSE_DIR, "pypi-packages-manifest.txt")

REQUIRED_LICENSE_TEXTS = {
    "cobble": "cobble-LICENSE.txt",
    "flatbuffers": "flatbuffers-LICENSE.txt",
    "freetype": "freetype-LICENSE.txt",
    "libsqlite": "libsqlite-blessing.txt",
    "lief": "lief-LICENSE.txt",
    "magika": "magika-LICENSE.txt",
    "markitdown": "markitdown-LICENSE.txt",
    "microsoft-ucrt": "microsoft-ucrt-LICENSE.txt",
    "microsoft-vcpp": "microsoft-vcpp-runtime-LICENSE.txt",
}

FALLBACK_PYPI_LICENSES = {
    "cobble": "BSD-3-Clause",
    "flatbuffers": "Apache-2.0",
    "lief": "Apache-2.0",
    "magika": "Apache-2.0",
    "markdownify": "MIT",
    "markitdown": "MIT",
    "pdfplumber": "MIT",
}

SPDX_ALIASES = {
    "Apache 2.0": "Apache-2.0",
    "Apache License 2.0": "Apache-2.0",
    "BSD": "BSD-3-Clause",
    "BSD 3-Clause": "BSD-3-Clause",
    "3-Clause BSD License": "BSD-3-Clause",
    "MIT License": "MIT",
    "PSFL": "PSF-2.0",
}


def normalize_license(value):
    value = value.strip()
    if value in SPDX_ALIASES:
        return SPDX_ALIASES[value]
    if value.startswith("BSD-3-Clause, Apache-2.0"):
        return "BSD-3-Clause OR Apache-2.0 (plus PDFium third-party licenses)"
    return value


def read_text(path):
    with open(path, "r", encoding="utf-8", errors="replace") as handle:
        return handle.read()


def normalize_name(value):
    return re.sub(r"[-_.]+", "-", value).lower()


def split_wheel_name(filename):
    match = re.match(r"^([A-Za-z0-9_.]+)-([0-9][^-]*)-", filename)
    if not match:
        return None
    return normalize_name(match.group(1)), match.group(2)


def load_lock_records():
    """Return {basename: license} for conda archives in pixi.lock."""
    records = {}
    current_file = None
    current_license = None

    def finish():
        if current_file:
            records[current_file] = current_license or ""

    for line in read_text(LOCK_PATH).splitlines():
        if line.startswith("- conda: "):
            finish()
            url = line[len("- conda: "):].strip()
            current_file = url.rsplit("/", 1)[-1]
            current_license = None
        elif line.startswith("- pypi: "):
            finish()
            current_file = None
            current_license = None
        else:
            if current_file and line.startswith("  license: "):
                current_license = line[len("  license: "):].strip()
    finish()
    return records


def load_pypi_manifest():
    records = {}
    if not os.path.isfile(PYPI_MANIFEST):
        return records
    for line in read_text(PYPI_MANIFEST).splitlines():
        if not line or line.startswith("#") or line.startswith("Name\t"):
            continue
        parts = line.split("\t")
        if len(parts) < 3:
            continue
        name, version, license_name = parts[0], parts[1], "\t".join(parts[2:])
        records[(normalize_name(name), version)] = license_name.strip()
    return records


def pack_members(pack_path):
    with open(pack_path, "rb") as handle:
        data = handle.read()
    if pack_path.endswith(".ps1"):
        header, archive = b"\n__END_HEADER__", b"\n__END_ARCHIVE__"
    else:
        header, archive = b"\n@@END_HEADER@@", b"\n@@END_ARCHIVE@@"
    start = data.find(header)
    end = data.find(archive, start + len(header))
    if start < 0 or end < 0:
        raise ValueError("pack markers not found")
    payload = base64.b64decode(data[start + len(header):end])
    with tarfile.open(fileobj=io.BytesIO(payload), mode="r:") as archive_file:
        for member in archive_file:
            name = member.name
            if name.startswith("channel/") and (
                name.endswith(".conda") or name.endswith(".tar.bz2")
            ):
                yield "conda", os.path.basename(name), None
            elif name.startswith("pypi/") and name.endswith(".whl"):
                handle = archive_file.extractfile(member)
                yield "wheel", os.path.basename(name), handle.read() if handle else b""


def wheel_license_info(data):
    """Return (has_license_file, metadata_license)."""
    with zipfile.ZipFile(io.BytesIO(data)) as wheel:
        names = wheel.namelist()
        has_file = any(
            re.search(r"(^|/)(LICEN[CS]E|COPYING|NOTICE)", name, re.IGNORECASE)
            for name in names
        )
        metadata_license = ""
        for name in names:
            if name.endswith(".dist-info/METADATA"):
                text = wheel.read(name).decode("utf-8", "replace")
                for line in text.splitlines():
                    if line.lower().startswith(("license:", "license-expression:")):
                        metadata_license = line.split(":", 1)[1].strip()
                        break
                break
    return has_file, metadata_license


def write_pypi_manifest():
    records = {}
    for name in sorted(os.listdir(PACK_DIR)):
        if not (name.startswith("kilo-") and (name.endswith(".ps1") or name.endswith(".sh"))):
            continue
        for kind, basename, data in pack_members(os.path.join(PACK_DIR, name)):
            if kind != "wheel":
                continue
            parsed = split_wheel_name(basename)
            if not parsed:
                continue
            pkg_name, version = parsed
            has_file, metadata_license = wheel_license_info(data)
            license_name = metadata_license or FALLBACK_PYPI_LICENSES.get(pkg_name, "")
            if not license_name:
                license_name = "UNKNOWN"
            records[(pkg_name, version)] = normalize_license(license_name)
    lines = [
        "# Generated by scripts/verify_licenses.py from packed wheel METADATA.",
        "Name\tVersion\tLicense",
    ]
    for (pkg_name, version) in sorted(records):
        lines.append("%s\t%s\t%s" % (pkg_name, version, records[(pkg_name, version)]))
    with open(PYPI_MANIFEST, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")
    print("wrote %s (%d packages)" % (PYPI_MANIFEST, len(records)))


def main():
    if "--help" in sys.argv or "-h" in sys.argv:
        print(__doc__.strip())
        return 0
    if "--write-pypi-manifest" in sys.argv:
        write_pypi_manifest()
        return 0

    errors = []
    conda_records = load_lock_records()
    pypi_records = load_pypi_manifest()

    for filename, license_name in REQUIRED_LICENSE_TEXTS.items():
        if not os.path.isfile(os.path.join(LICENSE_DIR, license_name)):
            errors.append("missing required license text: %s" % license_name)

    if not os.path.isfile(os.path.join(ROOT, "kilo-kit", "SOURCE_OFFER.md")):
        errors.append("missing kilo-kit/SOURCE_OFFER.md")

    pack_names = sorted(
        name for name in os.listdir(PACK_DIR)
        if name.startswith("kilo-") and (name.endswith(".ps1") or name.endswith(".sh"))
    )
    if not pack_names:
        errors.append("no packs found in %s" % PACK_DIR)
    if not os.path.isfile(PYPI_MANIFEST):
        errors.append("missing licenses/pypi-packages-manifest.txt")

    seen_conda = set()
    seen_wheels = set()
    for pack_name in pack_names:
        try:
            members = list(pack_members(os.path.join(PACK_DIR, pack_name)))
        except Exception as exc:
            errors.append("%s: cannot decode pack: %s" % (pack_name, exc))
            continue
        for kind, basename, data in members:
            if kind == "conda":
                seen_conda.add(basename)
                lowered = basename.lower()
                if lowered.startswith("mkl-") or "-mkl-" in lowered or lowered.endswith("_mkl.conda"):
                    errors.append("%s: forbidden MKL archive %s" % (pack_name, basename))
                license_name = conda_records.get(basename, "")
                if not license_name:
                    errors.append("%s: no conda license record for %s" % (pack_name, basename))
                elif "IntelSimplifiedSoftware" in license_name or "Intel Simplified" in license_name:
                    errors.append("%s: forbidden license for %s (%s)" % (pack_name, basename, license_name))
                continue

            parsed = split_wheel_name(basename)
            if not parsed:
                errors.append("%s: cannot parse wheel name %s" % (pack_name, basename))
                continue
            pkg_name, version = parsed
            seen_wheels.add((pkg_name, version))
            manifest_license = pypi_records.get((pkg_name, version), "")
            if not manifest_license or manifest_license == "UNKNOWN":
                errors.append("%s: no PyPI license record for %s %s" % (pack_name, pkg_name, version))
                continue
            has_file, metadata_license = wheel_license_info(data)
            text_file = os.path.join(LICENSE_DIR, "%s-LICENSE.txt" % pkg_name)
            if not has_file and not metadata_license and not os.path.isfile(text_file):
                errors.append("%s: no wheel license text/record for %s" % (pack_name, basename))

    print("verified %d packs, %d conda archives, %d wheels" % (len(pack_names), len(seen_conda), len(seen_wheels)))
    if errors:
        for error in errors:
            print("ERROR: " + error, file=sys.stderr)
        return 1
    print("license verification passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
