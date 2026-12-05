#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAUNCHER_DIR="$BASE_DIR/kilo-kit/launcher"

if [ ! -f "$LAUNCHER_DIR/Start-Kilo.vbs" ]; then
    echo "[ERROR] Launcher files missing in $LAUNCHER_DIR" >&2
    exit 1
fi

if [ ! -d "$BASE_DIR/kilo-kit/bin" ] || [ ! -d "$BASE_DIR/kilo-kit/opt" ]; then
    echo "[ERROR] Missing kilo-kit/bin or kilo-kit/opt. Download kilo-kit-vendor-assets.zip from the GitHub Releases page, extract it to the repository root, verify its SHA256 against the SHA256SUMS.txt file attached to the GitHub Release, and rerun build.sh." >&2
    exit 1
fi

if ! command -v zip >/dev/null 2>&1; then
    echo "[ERROR] zip is required to build release archives." >&2
    exit 1
fi

PYTHON_BIN="${PYTHON_BIN:-python3}"
if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
    PYTHON_BIN="python"
fi
if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
    echo "[ERROR] Python 3 is required for license verification." >&2
    exit 1
fi
"$PYTHON_BIN" "$BASE_DIR/scripts/verify_licenses.py"
if [ "$?" -ne 0 ]; then
    echo "[ERROR] License verification failed; refusing to build release archives." >&2
    exit 1
fi

mkdir -p "$BASE_DIR/dist"
trap 'rm -rf "$BASE_DIR"/dist/stage-*' EXIT

for entry in "linux-64:sh" "osx-arm64:sh" "win-64:ps1"; do
    PLAT="${entry%%:*}"
    EXT="${entry##*:}"
    STAGE_PARENT="$BASE_DIR/dist/stage-$PLAT"
    ROOT_STAGE="$STAGE_PARENT/kilo-kit"
    INT_STAGE="$ROOT_STAGE/_internal"

    rm -rf "$STAGE_PARENT"
    mkdir -p "$INT_STAGE/bin/$PLAT" "$INT_STAGE/packs" "$INT_STAGE/opt"

    cp -f "$LAUNCHER_DIR/README.txt" "$ROOT_STAGE/"
    cp -f "$BASE_DIR/kilo-kit/.cbmignore" "$ROOT_STAGE/"
    case "$PLAT" in
        win-64)
            cp -f "$LAUNCHER_DIR/Start-Kilo.vbs" "$LAUNCHER_DIR/kilo.cmd" "$ROOT_STAGE/"
            cp -f "$LAUNCHER_DIR/gui-launcher.ps1" "$LAUNCHER_DIR/kilo-cli.ps1" "$INT_STAGE/"
            ;;
        osx-arm64)
            cp -f "$LAUNCHER_DIR/kilo" "$LAUNCHER_DIR/Start-Kilo.command" "$ROOT_STAGE/"
            ;;
        linux-64)
            cp -f "$LAUNCHER_DIR/kilo" "$ROOT_STAGE/"
            ;;
    esac

    cp -f "$BASE_DIR"/kilo-kit/*.sh "$BASE_DIR"/kilo-kit/*.ps1 \
          "$BASE_DIR/kilo-kit/kilo-tpl" "$BASE_DIR/kilo-kit/oc" \
          "$BASE_DIR/kilo-kit/THIRD_PARTY_NOTICES.md" "$BASE_DIR/kilo-kit/SOURCE_OFFER.md" "$INT_STAGE/"
    cp -R "$BASE_DIR/kilo-kit/scripts" "$INT_STAGE/scripts"
    rm -rf "$INT_STAGE/scripts/__pycache__"
    cp -R "$BASE_DIR/kilo-kit/licenses" "$BASE_DIR/kilo-kit/rules" "$INT_STAGE/"
    cp -R "$BASE_DIR/kilo-kit/templates" "$ROOT_STAGE/templates"
    # The personal space is never staged or packaged.
    rm -rf "$ROOT_STAGE/user" "$INT_STAGE/user"
    cp -f "$BASE_DIR/kilo-kit/bin/$PLAT/"* "$INT_STAGE/bin/$PLAT/"
    cp -f "$BASE_DIR"/kilo-kit/packs/kilo-*-"$PLAT.$EXT" "$INT_STAGE/packs/"

    LINUX_CBM="$BASE_DIR/kilo-kit/bin/linux-64/codebase-memory-mcp"
    if [ "$PLAT" != "linux-64" ] && [ -f "$LINUX_CBM" ]; then
        mkdir -p "$INT_STAGE/remote-bin"
        cp -f "$LINUX_CBM" "$INT_STAGE/remote-bin/"
    fi

    if [ -d "$BASE_DIR/kilo-kit/opt/ghidra" ]; then
        cp -R "$BASE_DIR/kilo-kit/opt/ghidra" "$INT_STAGE/opt/ghidra"
    fi

    if [ -d "$BASE_DIR/kilo-kit/opt/jadx" ]; then
        cp -R "$BASE_DIR/kilo-kit/opt/jadx" "$INT_STAGE/opt/jadx"
    fi

    if [ -d "$BASE_DIR/kilo-kit/opt/rea-$PLAT" ]; then
        cp -R "$BASE_DIR/kilo-kit/opt/rea-$PLAT" "$INT_STAGE/opt/rea"
        find "$INT_STAGE/opt/rea" -type d -name ".bin" | while IFS= read -r bin_dir; do
            rm -rf "$bin_dir"
        done
    fi

    # Preserve Unix executable bits inside the staged zip.
    for staged in \
        "$ROOT_STAGE/kilo" \
        "$ROOT_STAGE/Start-Kilo.command" \
        "$INT_STAGE/init.sh" \
        "$INT_STAGE/kilo-tpl" \
        "$INT_STAGE/oc"; do
        if [ -f "$staged" ]; then
            chmod +x "$staged"
        fi
    done
    if [ -d "$INT_STAGE/bin/$PLAT" ]; then
        chmod +x "$INT_STAGE/bin/$PLAT/"* 2>/dev/null || true
    fi
    if [ -d "$INT_STAGE/remote-bin" ]; then
        chmod +x "$INT_STAGE/remote-bin/"* 2>/dev/null || true
    fi
    if [ -d "$INT_STAGE/opt/ghidra" ]; then
        find "$INT_STAGE/opt/ghidra" -type f \( \
            -path "*/os/linux_x86_64/*" -o -path "*/os/mac_arm_64/*" -o \
            -name "*.sh" -o -name "ghidraRun" -o -name "analyzeHeadless" -o \
            \( -path "*/support/*" ! -name "*.*" \) \
        \) -exec chmod +x {} \;
    fi
    if [ -d "$INT_STAGE/opt/jadx/bin" ]; then
        chmod +x "$INT_STAGE/opt/jadx/bin/jadx" "$INT_STAGE/opt/jadx/bin/jadx-gui" 2>/dev/null || true
    fi

    ZIP_OUT="$BASE_DIR/dist/kilo-kit-$PLAT.zip"
    rm -f "$ZIP_OUT"
    (cd "$STAGE_PARENT" && zip -rq "$ZIP_OUT" kilo-kit -x 'kilo-kit/user/*' -x 'kilo-kit/_internal/user/*')
    rm -rf "$STAGE_PARENT"

    echo "[OK] Created $ZIP_OUT"
done

"$PYTHON_BIN" "$BASE_DIR/scripts/write_sha256sums.py" "$BASE_DIR/dist"

echo ""
echo "=== Release Archives ==="
ls -lh "$BASE_DIR/dist/"*.zip
