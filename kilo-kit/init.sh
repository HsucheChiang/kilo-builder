#!/usr/bin/env bash
set -e

KIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KILO_INTERNAL="$KIT_DIR"
PROFILE="${1:-core}"

if [ "$PROFILE" != "core" ] && [ "$PROFILE" != "full" ]; then
    echo "Usage: $0 [core|full] (default: core)"
    exit 1
fi

OS="$(uname -s)"
case "$OS" in
    Linux)  PLAT="linux-64" ;;
    Darwin) PLAT="osx-arm64" ;;
    *)      echo "Unsupported OS: $OS"; exit 1 ;;
esac

KIT_REAL="$(cd "$KIT_DIR" && pwd -P)"
if [ "$OS" = "Darwin" ]; then
    KIT_FS="$(mount | awk -v p="$KIT_REAL" '
        { i = index($0, " on "); if (!i) next; rest = substr($0, i + 4); j = index(rest, " ("); if (!j) next
          mp = substr(rest, 1, j - 1); fs = substr(rest, j + 2); sub(/[,)].*/, "", fs)
          if ((p == mp || mp == "/" || index(p, mp "/") == 1) && length(mp) >= best) { best = length(mp); found = fs } }
        END { print found }')"
else
    KIT_FS="$(stat -f -c %T "$KIT_REAL" 2>/dev/null || true)"
fi
case "$KIT_FS" in
    9p|nfs|nfs4|v9fs|smbfs|cifs|smb3)
        echo "[ERROR] kilo-kit is on a remote filesystem ($KIT_FS). Extract it into a native Linux/macOS filesystem such as ~/dev and rerun init.sh." >&2
        exit 1
        ;;
esac

PACK_SH="$KIT_DIR/packs/kilo-$PROFILE-$PLAT.sh"
if [ ! -f "$PACK_SH" ]; then
    echo "[ERROR] Pack not found: $PACK_SH"
    exit 1
fi

cd "$KIT_DIR"
chmod +x kilo-tpl oc "bin/$PLAT/"*
[ -d "$KILO_INTERNAL/opt/jadx/bin" ] && chmod +x "$KILO_INTERNAL/opt/jadx/bin/"* || true
if [ "$OS" = "Darwin" ]; then
    xattr -dr com.apple.quarantine "$KIT_DIR/bin/$PLAT" "$KIT_DIR/opt" 2>/dev/null || true
fi
if [ -d "$KIT_DIR/opt/ghidra" ]; then
    find "$KIT_DIR/opt/ghidra" -type f \( -path "*/os/linux_x86_64/*" -o -path "*/os/mac_arm_64/*" -o -name "*.sh" -o -name "ghidraRun" -o -name "analyzeHeadless" -o \( -path "*/support/*" ! -name "*.*" \) \) -exec chmod +x {} +
fi

CURRENT_PROFILE=""
[ -f "$KIT_DIR/.active-profile" ] && CURRENT_PROFILE="$(cat "$KIT_DIR/.active-profile")"

if [ ! -d "$KIT_DIR/env" ] || [ "$CURRENT_PROFILE" != "$PROFILE" ]; then
    if [ -d "$KIT_DIR/env" ]; then
        echo "[$PLAT] Switching environment from '$CURRENT_PROFILE' to '$PROFILE'..."
    fi
    rm -rf "$KIT_DIR/env"
    echo "[$PLAT] Extracting '$PROFILE' offline environment in-place (zero global modification)..."
    chmod +x "$PACK_SH"
    "$PACK_SH"
    echo "$PROFILE" > "$KIT_DIR/.active-profile"
else
    echo "[$PLAT] Profile '$PROFILE' is already initialized."
fi

echo "[DONE] Active profile: $PROFILE"
echo "       Navigate to your project and run the 'kilo' launcher (or: _internal/kilo-tpl sync)"