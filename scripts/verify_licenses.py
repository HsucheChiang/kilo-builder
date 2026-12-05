#!/usr/bin/env python3
"""Verify packed artifacts, license records, and release compliance.

The release packs contain self-extracting base64 tar archives. Each conda
package is checked against the license metadata in licenses/pixi.lock, and each
wheel is checked against licenses/pypi-packages-manifest.txt plus the wheel's
own license files and metadata. Proprietary MKL archives are rejected.

Additional release gates:
  * The root pixi.lock and kilo-kit/licenses/pixi.lock must be byte-identical.
  * Standalone GPL expressions are rejected unless the component is covered by
    the written offer in kilo-kit/SOURCE_OFFER.md; AGPL is always rejected.
    LGPL and linking/runtime exceptions (LLVM, Classpath, GCC) are allowed.
  * kilo-kit/THIRD_PARTY_NOTICES.md must exist, be non-empty, and mention the
    core toolchain components shipped in the packs.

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
ROOT_LOCK_PATH = os.path.join(ROOT, "pixi.lock")
PYPI_MANIFEST = os.path.join(LICENSE_DIR, "pypi-packages-manifest.txt")
SOURCE_OFFER_PATH = os.path.join(ROOT, "kilo-kit", "SOURCE_OFFER.md")
THIRD_PARTY_NOTICES_PATH = os.path.join(ROOT, "kilo-kit", "THIRD_PARTY_NOTICES.md")

REQUIRED_NOTICE_COMPONENTS = [
    "OpenCode",
    "Kilo Code",
    "codebase-memory-mcp",
    "Ghidra",
    "jadx",
    "REA",
    "OpenJDK",
    "Node.js",
    "LLVM",
    "Clang",
    "LLDB",
    "Zig",
    "CMake",
    "Ninja",
    "Zstandard",
    "LZ4",
    "yara-python",
    "clang-tools",
    "construct",
    "pyserial",
    "capstone",
    "pyelftools",
    "binwalk",
    "dtc",
    "markitdown",
    "Magika",
    "FlatBuffers",
    "cobble",
    "LIEF",
    "ripgrep",
    "fd-find",
    "ast-grep",
    "pandoc",
    "Poppler",
    "cppcheck",
    "ccache",
    "OpenBLAS",
    "SQLite",
    "FreeType",
    "Microsoft",
]

ALLOWED_LICENSE_EXCEPTIONS = ("llvm-exception", "classpath-exception", "gcc-exception")
GPL_TERM_RE = re.compile(r"^GPL(?:-[0-9][A-Za-z0-9.+-]*)?$", re.IGNORECASE)
AGPL_TOKEN_RE = re.compile(
    r"(?<![A-Za-z])AGPL(?:-[0-9][A-Za-z0-9.+-]*)?", re.IGNORECASE
)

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


def conda_package_name(basename):
    """Return the package name portion of a conda archive filename."""
    stem = re.sub(r"\.(?:conda|tar\.bz2)$", "", basename, flags=re.IGNORECASE)
    parts = stem.rsplit("-", 2)
    return parts[0] if len(parts) == 3 else stem


def load_source_offer_packages():
    """Return package names explicitly covered by the written source offer.

    The kit intentionally ships a small set of audited GPL command-line tools
    (for example pandoc, poppler, cppcheck, and ccache). They are permitted only
    when the written offer lists the component, so a new standalone GPL package
    fails verification until it is audited and documented. AGPL is never allowed.
    """
    approved = set()
    if not os.path.isfile(SOURCE_OFFER_PATH):
        return approved
    for line in read_text(SOURCE_OFFER_PATH).splitlines():
        if not line.startswith("| `"):
            continue
        parts = line.split("|")
        if len(parts) < 4:
            continue
        name = parts[1].strip().strip("`").strip()
        if name:
            approved.add(name.lower())
    return approved


def _strip_outer_parens(expr):
    expr = expr.strip()
    while expr.startswith("(") and expr.endswith(")"):
        depth = 0
        whole = True
        for index, char in enumerate(expr):
            if char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
                if depth == 0 and index != len(expr) - 1:
                    whole = False
                    break
        if not whole:
            break
        expr = expr[1:-1].strip()
    return expr


def _split_top_level(expr, operator):
    """Split on a top-level SPDX AND/OR operator, respecting parentheses."""
    parts = []
    depth = 0
    start = 0
    marker = " %s " % operator
    upper = expr.upper()
    index = 0
    while index < len(expr):
        char = expr[index]
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
        elif depth == 0 and upper.startswith(marker, index):
            parts.append(expr[start:index])
            index += len(marker)
            start = index
            continue
        index += 1
    parts.append(expr[start:])
    return [part.strip() for part in parts if part.strip()]


def _license_term_allowed(term, package_name, approved):
    term = _strip_outer_parens(term)
    if not term:
        return True, None
    if AGPL_TOKEN_RE.search(term):
        return False, "AGPL is not permitted"

    if " WITH " in term.upper():
        base, exception = re.split(r"\s+WITH\s+", term, maxsplit=1, flags=re.IGNORECASE)
        lowered = exception.strip().lower()
        if any(token in lowered for token in ALLOWED_LICENSE_EXCEPTIONS):
            return True, None
        term = base.strip()

    if re.match(r"^LGPL", term, re.IGNORECASE):
        return True, None
    if GPL_TERM_RE.match(term):
        if package_name and package_name.lower() in approved:
            return True, None
        return False, (
            "standalone %s is not listed in SOURCE_OFFER.md" % term
        )
    return True, None


def license_expression_reason(expr, package_name, approved):
    """Return a policy reason when the expression is not acceptable."""
    expr = _strip_outer_parens(expr)
    if not expr:
        return None

    # AGPL is never allowed, even as one branch of a disjunction.
    if AGPL_TOKEN_RE.search(expr):
        return "AGPL is not permitted"

    or_parts = _split_top_level(expr, "OR")
    if len(or_parts) > 1:
        reasons = []
        for part in or_parts:
            reason = license_expression_reason(part, package_name, approved)
            if reason is None:
                return None
            reasons.append(reason)
        return reasons[0] or "no permitted alternative"

    and_parts = _split_top_level(expr, "AND")
    if len(and_parts) > 1:
        for part in and_parts:
            reason = license_expression_reason(part, package_name, approved)
            if reason is not None:
                return reason
        return None

    _, reason = _license_term_allowed(expr, package_name, approved)
    return reason


def license_policy_reason(license_name, package_name, approved):
    if not license_name or license_name == "UNKNOWN":
        return None
    return license_expression_reason(license_name, package_name, approved)


def check_lockfile_sync():
    errors = []
    if not os.path.isfile(ROOT_LOCK_PATH):
        errors.append("missing root pixi.lock")
    if not os.path.isfile(LOCK_PATH):
        errors.append("missing kilo-kit/licenses/pixi.lock")
    if os.path.isfile(ROOT_LOCK_PATH) and os.path.isfile(LOCK_PATH):
        with open(ROOT_LOCK_PATH, "rb") as handle:
            root_data = handle.read()
        with open(LOCK_PATH, "rb") as handle:
            kit_data = handle.read()
        if root_data != kit_data:
            errors.append(
                "pixi.lock mismatch: root pixi.lock and "
                "kilo-kit/licenses/pixi.lock are not byte-identical"
            )
    return errors


def check_third_party_notices():
    errors = []
    if not os.path.isfile(THIRD_PARTY_NOTICES_PATH):
        return ["missing kilo-kit/THIRD_PARTY_NOTICES.md"]
    text = read_text(THIRD_PARTY_NOTICES_PATH)
    if not text.strip():
        return ["kilo-kit/THIRD_PARTY_NOTICES.md is empty"]
    lowered = text.lower()
    missing = [
        component
        for component in REQUIRED_NOTICE_COMPONENTS
        if component.lower() not in lowered
    ]
    if missing:
        errors.append(
            "kilo-kit/THIRD_PARTY_NOTICES.md is missing components: %s"
            % ", ".join(missing)
        )
    return errors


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
    approved_copyleft = load_source_offer_packages()

    errors.extend(check_lockfile_sync())
    errors.extend(check_third_party_notices())

    for filename, license_name in REQUIRED_LICENSE_TEXTS.items():
        if not os.path.isfile(os.path.join(LICENSE_DIR, license_name)):
            errors.append("missing required license text: %s" % license_name)

    if not os.path.isfile(SOURCE_OFFER_PATH):
        errors.append("missing kilo-kit/SOURCE_OFFER.md")

    policy_seen = set()
    for basename, license_name in conda_records.items():
        package_name = conda_package_name(basename)
        key = (package_name.lower(), license_name)
        if key in policy_seen:
            continue
        policy_seen.add(key)
        reason = license_policy_reason(license_name, package_name, approved_copyleft)
        if reason:
            errors.append(
                "conda %s: license policy violation (%s): %s"
                % (basename, license_name, reason)
            )

    for (package_name, version), license_name in pypi_records.items():
        reason = license_policy_reason(license_name, package_name, approved_copyleft)
        if reason:
            errors.append(
                "pypi %s %s: license policy violation (%s): %s"
                % (package_name, version, license_name, reason)
            )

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
