# Shared POSIX launch environment for kilo-kit startup scripts.
# Sourced by launcher/kilo and oc. It resolves the single personal space,
# isolates native auth/state under <user_dir>/data/, imports <user_dir>/.env
# with host environment winning, and runs an idempotent template sync.
#
# Side-effect free to source more than once: existing variables are never
# overwritten and repeated syncs are no-ops.

if [ -z "${KILO_INTERNAL:-}" ]; then
    KILO_INTERNAL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi

if [ "$(basename "$KILO_INTERNAL")" = "_internal" ]; then
    KILO_KIT_BASE="$(dirname "$KILO_INTERNAL")"
else
    KILO_KIT_BASE="$KILO_INTERNAL"
fi

KILO_USER_DIR="${KILO_USER_DIR:-$KILO_KIT_BASE/user}"
export KILO_USER_DIR

# jadx ships under opt/jadx; expose its launchers and cap the JVM heap.
if [ -d "$KILO_INTERNAL/opt/jadx/bin" ]; then
    case ":$PATH:" in
        *":$KILO_INTERNAL/opt/jadx/bin:"*) ;;
        *) PATH="$KILO_INTERNAL/opt/jadx/bin:$PATH" ;;
    esac
    export PATH
fi
if [ -z "${JADX_OPTS:-}" ]; then
    JADX_OPTS="-Xmx4g"
    export JADX_OPTS
fi

KILO_DATA_DIR="$KILO_USER_DIR/data"
export XDG_DATA_HOME="$KILO_DATA_DIR"
export XDG_CONFIG_HOME="$KILO_DATA_DIR/config"
export XDG_CACHE_HOME="$KILO_DATA_DIR/cache"
export XDG_STATE_HOME="$KILO_DATA_DIR/state"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME" 2>/dev/null || true

# Import KEY=VALUE pairs from an env file without overriding inherited values.
kilo_load_env_file() {
    local file="$1"
    [ -f "$file" ] || return 0
    local line key value
    while IFS= read -r line || [ -n "$line" ]; do
        # Strip a UTF-8 BOM (Notepad / PowerShell 5.1 may write one) so the
        # first variable name is not polluted.
        line="${line#$'\xEF\xBB\xBF'}"
        case "$line" in
            ''|'#'*) continue ;;
            *=*) ;;
            *) continue ;;
        esac
        key="${line%%=*}"
        value="${line#*=}"
        key="${key#"${key%%[![:space:]]*}"}"
        key="${key%"${key##*[![:space:]]}"}"
        case "$key" in
            ''|[0-9]*|*[!A-Za-z0-9_]*) continue ;;
        esac
        case "$value" in
            \"*\") value="${value#\"}"; value="${value%\"}" ;;
            \'*\') value="${value#\'}"; value="${value%\'}" ;;
        esac
        if [ -z "${!key+x}" ]; then
            export "$key=$value"
        fi
    done < "$file"
}

kilo_python() {
    local candidate
    for candidate in "$KILO_INTERNAL/env/bin/python3" "$KILO_INTERNAL/env/bin/python"; do
        if [ -x "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    candidate="$(command -v python3 2>/dev/null || true)"
    [ -n "$candidate" ] || candidate="$(command -v python 2>/dev/null || true)"
    if [ -n "$candidate" ]; then
        printf '%s\n' "$candidate"
    fi
    return 0
}

kilo_sync() {
    local python output status
    python="$(kilo_python)"
    [ -n "$python" ] || return 0
    output="$("$python" "$KILO_INTERNAL/scripts/tpl_core.py" sync 2>&1)" || status=$?
    if [ "${status:-0}" -ne 0 ] && [ -n "$output" ]; then
        printf '%s\n' "$output" >&2
    fi
    return 0
}

kilo_load_env_file "$KILO_USER_DIR/.env"

if [ -f ".kilo-hybrid.env" ]; then
    printf '[kilo] legacy .kilo-hybrid.env is still loaded for compatibility; migrate to %s/.env plus .kilo-hybrid.md.\n' "$KILO_USER_DIR" >&2
    kilo_load_env_file ".kilo-hybrid.env"
fi

# A parent launcher that already synced exports KILO_SYNC_DONE=1 so a nested
# launcher (for example launcher/kilo calling oc) does not sync twice.
if [ "${KILO_SYNC_DONE:-0}" != "1" ]; then
    kilo_sync
fi