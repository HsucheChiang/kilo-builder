#!/usr/bin/env bash
KIT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="$(osascript -e 'POSIX path of (choose folder with prompt "Select Project Folder for kilo-kit:")' 2>/dev/null || true)"
if [ -n "$TARGET_DIR" ]; then
    cd "$TARGET_DIR"
    exec "$KIT_ROOT/kilo"
fi