#!/usr/bin/env python3
"""kilo-kit template engine.

Single cross-platform implementation of project mounting. `kilo-tpl` and
`kilo-tpl.ps1` are thin forwarders to this file so bash and PowerShell can
never drift apart.

Subcommands:
  sync    (alias: apply)        idempotent project mount
  hybrid  (alias: apply-hybrid) create .kilo-hybrid.md, then sync
  runtime-dir                   print the CBM daemon runtime directory
  clean                         remove generated project files

Only the Python standard library is used. User config is plain JSON parsed
with json.loads(); there is no hand-written JSONC parser.
"""

import getpass
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
KIT_INTERNAL = os.path.dirname(SCRIPT_DIR)
if os.path.basename(KIT_INTERNAL) == "_internal":
    KIT_BASE = os.path.dirname(KIT_INTERNAL)
else:
    KIT_BASE = KIT_INTERNAL

MARKER = "# >>> kilo-tpl >>>"
END_MARKER = "# <<< kilo-tpl <<<"
MCP_TIMEOUT_MS = 300000
REMOTE_CACHE_FS = ("nfs", "nfs4", "9p", "v9fs", "smbfs", "cifs", "smb3")
# POSIX AF_UNIX sun_path is 104 bytes on macOS (103 usable) and 108 on Linux.
# The CBM daemon appends "cbm-daemon-<uid>/cbm-<16hex>.startup-v2.lock", so the
# runtime directory must stay short enough for that suffix to fit.
SUN_PATH_MAX = 103
RUNTIME_SOCKET_RESERVE = 64
EXCLUDE_ENTRIES = [
    "kilo.code-workspace",
    "opencode.json",
    ".kilo/",
    ".kilocode/",
    ".kilocodeignore",
    ".kilo-cache/",
    ".kilo-hybrid.env",
]

HYBRID_TEMPLATE = """# Hybrid Mode: Remote Build Host & Boards

- Remote build host (SSH): `ssh BUILD_HOST "cd REMOTE_PATH && make -j8"` - run heavy builds where the toolchain lives.
- Linux board (SSH): `ssh root@BOARD_HOST` - deploy modules/binaries and read `dmesg` on the target.
- Android board (ADB, using the host-provided adb): `adb -s SERIAL push out/app /data/local/tmp/ && adb shell /data/local/tmp/app`.
- Copy remote artifacts into `.kilo-cache/remote/` before local `rea`/`llvm-*` analysis (`scp` or `adb pull` with a host adb).
- Local side: edit sources, run `clang -fsyntax-only`, and analyze pulled binaries with `.kilo-cache/remote/` paths.
- Keep credentials in `kilo-kit/user/.env`; this file only documents hosts and commands.
"""


class ConfigError(Exception):
    pass


def usage():
    sys.stderr.write(
        "Usage: tpl_core.py {sync|apply|hybrid|apply-hybrid|runtime-dir|clean}\n"
        "  sync                 apply builtin defaults and user/config.json\n"
        "  apply                alias for sync\n"
        "  hybrid [ssh] [path]  create .kilo-hybrid.md when missing, then sync\n"
        "  apply-hybrid         alias for hybrid\n"
        "  runtime-dir          print the CBM daemon runtime directory\n"
        "  clean                remove generated project files and caches\n"
    )


def platform_key():
    if sys.platform.startswith("win"):
        return "win-64"
    if sys.platform == "darwin":
        return "osx-arm64"
    return "linux-64"


def is_windows():
    return platform_key() == "win-64"


def join(*parts):
    return os.path.normpath(os.path.join(*parts))


def resolve_user_dir():
    override = os.environ.get("KILO_USER_DIR", "").strip()
    if override:
        return os.path.abspath(os.path.expanduser(override))
    return join(KIT_BASE, "user")


def active_profile():
    path = join(KIT_INTERNAL, ".active-profile")
    try:
        with open(path, "r", encoding="utf-8-sig") as handle:
            profile = handle.read().strip()
    except OSError:
        return "core"
    return profile if profile in ("core", "full") else "core"


def is_inside_kit(path):
    current = os.path.normcase(os.path.abspath(path))
    kit = os.path.normcase(os.path.abspath(KIT_BASE))
    return current == kit or current.startswith(kit + os.sep)


def strip_comments(value):
    if isinstance(value, dict):
        return {
            key: strip_comments(item)
            for key, item in value.items()
            if not (isinstance(key, str) and key.startswith("_"))
        }
    if isinstance(value, list):
        return [strip_comments(item) for item in value]
    return value


def load_user_config(user_dir):
    path = join(user_dir, "config.json")
    if not os.path.isfile(path):
        return None
    try:
        with open(path, "r", encoding="utf-8-sig") as handle:
            raw = handle.read()
    except OSError:
        return None
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise ConfigError(
            "%s: line %d column %d: %s" % (path, exc.lineno, exc.colno, exc.msg)
        )
    if not isinstance(data, dict):
        raise ConfigError("%s: top-level value must be a JSON object" % path)
    return strip_comments(data)


def java_home():
    env_dir = join(KIT_INTERNAL, "env")
    if is_windows():
        library = join(env_dir, "Library")
        if os.path.isfile(join(library, "bin", "java.exe")):
            return library
        jvm = join(library, "lib", "jvm")
        if os.path.isfile(join(jvm, "bin", "java.exe")):
            return jvm
        return env_dir
    jvm = join(env_dir, "lib", "jvm")
    if os.path.isfile(join(jvm, "bin", "java")):
        return jvm
    return env_dir


def node_exe():
    env_dir = join(KIT_INTERNAL, "env")
    if is_windows():
        direct = join(env_dir, "node.exe")
        if os.path.isfile(direct):
            return direct
        return join(env_dir, "Library", "bin", "node.exe")
    return join(env_dir, "bin", "node")


def _secure_dir(path):
    """Create a 0700 directory owned by the current uid; refuse symlinks."""
    try:
        os.makedirs(path, mode=0o700, exist_ok=True)
        info = os.lstat(path)
    except OSError as exc:
        raise ConfigError("cannot create runtime directory %s: %s" % (path, exc))
    if stat.S_ISLNK(info.st_mode):
        raise ConfigError("runtime directory %s is a symlink" % path)
    if not stat.S_ISDIR(info.st_mode):
        raise ConfigError("runtime directory %s is not a directory" % path)
    if hasattr(os, "getuid") and info.st_uid != os.getuid():
        raise ConfigError(
            "runtime directory %s is owned by uid %d, not %d"
            % (path, info.st_uid, os.getuid())
        )
    try:
        os.chmod(path, 0o700)
    except OSError as exc:
        raise ConfigError("cannot set 0700 on %s: %s" % (path, exc))
    return path


def _runtime_candidates():
    """Ordered (parent, base) pairs for the decoupled POSIX runtime directory."""
    uid = os.getuid() if hasattr(os, "getuid") else 0
    candidates = []
    if sys.platform != "darwin":
        xdg = os.environ.get("XDG_RUNTIME_DIR", "")
        if xdg:
            candidates.append((xdg, os.path.join(xdg, "kc")))
    candidates.append(("/tmp", os.path.join("/tmp", "kc-%d" % uid)))
    return candidates


def cbm_runtime_dir(project):
    """Return the CBM daemon coordination directory for a project.

    POSIX AF_UNIX addresses cannot exceed 103 bytes, so the daemon socket cannot
    live under the project path. The directory is derived from a hash of the
    real project path and placed in a short, user-owned 0700 directory. Windows
    keeps the project-local layout.
    """
    if is_windows():
        return join(project, ".kilo-cache", "cbm-rt")
    digest = hashlib.sha256(os.path.realpath(project).encode("utf-8")).hexdigest()[:8]
    for parent, base in _runtime_candidates():
        leaf = os.path.join(base, digest)
        if len(leaf.encode("utf-8")) + RUNTIME_SOCKET_RESERVE > SUN_PATH_MAX:
            continue
        if not os.path.isdir(parent) or not os.access(parent, os.W_OK):
            continue
        try:
            _secure_dir(base)
            _secure_dir(leaf)
        except ConfigError:
            continue
        return leaf
    raise ConfigError(
        "no POSIX runtime directory fits the %d-byte socket limit" % SUN_PATH_MAX
    )


def cbm_entry(project):
    name = "codebase-memory-mcp.exe" if is_windows() else "codebase-memory-mcp"
    exe = join(KIT_INTERNAL, "bin", platform_key(), name)
    cache = join(project, ".kilo-cache")
    return {
        "type": "local",
        "command": [exe],
        "enabled": True,
        "timeout": MCP_TIMEOUT_MS,
        "environment": {
            "CBM_CACHE_DIR": join(cache, "cbm"),
            "CBM_RUNTIME_DIR": cbm_runtime_dir(project),
            "XDG_CONFIG_HOME": join(cache, "cfg"),
            "XDG_CACHE_HOME": join(cache, "cache"),
            "XDG_DATA_HOME": join(cache, "data"),
        },
    }


def rea_entry():
    entry = join(
        KIT_INTERNAL, "opt", "rea", "node_modules", "rea-agents", "scripts", "rea.mjs"
    )
    if not os.path.isfile(entry):
        return None
    return {
        "type": "local",
        "command": [node_exe(), entry, "mcp"],
        "enabled": False,
        "timeout": MCP_TIMEOUT_MS,
        "environment": {
            "GHIDRA_INSTALL_DIR": join(KIT_INTERNAL, "opt", "ghidra"),
            "JAVA_HOME": java_home(),
            "REA_GHIDRA_STARTUP_TIMEOUT_MS": "120000",
        },
    }


def builtin_instructions(profile):
    items = [".kilo/rules/embedded-core.md"]
    if profile == "full":
        items.append(".kilo/rules/re-tools.md")
    items.append(".kilo/rules/isolated-env.md")
    return items


def base_config(project, profile):
    mcp = {"cbm": cbm_entry(project)}
    if profile == "full":
        rea = rea_entry()
        if rea:
            mcp["rea"] = rea
    return {"instructions": builtin_instructions(profile), "mcp": mcp}


def normalize_rule(value, kit_base):
    if not isinstance(value, str):
        return None
    value = value.strip()
    if not value:
        return None
    value = os.path.expanduser(value)
    if not os.path.isabs(value):
        value = join(kit_base, value)
    return os.path.normpath(value)


def assemble_instructions(builtin, user, project):
    entries = [(item, item) for item in builtin]
    custom = user.get("instructions") if isinstance(user, dict) else None
    if isinstance(custom, str):
        custom = [custom]
    if isinstance(custom, list):
        for value in custom:
            resolved = normalize_rule(value, KIT_BASE)
            if resolved:
                entries.append((value.strip(), resolved))
    hybrid = join(project, ".kilo-hybrid.md")
    if os.path.isfile(hybrid):
        entries.append((hybrid, hybrid))
    seen = set()
    unique = []
    for raw, resolved in entries:
        key = resolved if os.path.isabs(resolved) else join(project, resolved)
        key = os.path.normcase(os.path.normpath(key))
        if key in seen:
            continue
        seen.add(key)
        unique.append(resolved)
    return unique


def deep_merge(base, override):
    """Recursively merge dicts; lists and scalars from override replace base."""
    if isinstance(base, dict) and isinstance(override, dict):
        result = dict(base)
        for key, value in override.items():
            if key in result:
                result[key] = deep_merge(result[key], value)
            else:
                result[key] = value
        return result
    return override


def merge_mcp(base, user):
    """Deep-merge user mcp entries with two toggle shortcuts.

    - False: remove the entry from the final config.
    - True: keep the builtin definition unchanged (ignored when absent).
    - Any object: deep-merge into the builtin entry (or add it verbatim).
    """
    result = dict(base)
    if not isinstance(user, dict):
        return result
    for name, value in user.items():
        if value is False:
            result.pop(name, None)
        elif value is True:
            continue
        elif isinstance(value, dict):
            current = result.get(name)
            result[name] = (
                deep_merge(current, value) if isinstance(current, dict) else dict(value)
            )
        else:
            result[name] = value
    return result


def validate_mcp(mcp):
    """Drop incomplete mcp entries so OpenCode cannot crash on user typos."""
    result = {}
    for name, entry in mcp.items():
        reason = None
        if not isinstance(entry, dict):
            reason = "entry is not an object"
        elif "type" not in entry:
            reason = "missing 'type'"
        elif entry.get("type") == "local" and not entry.get("command"):
            reason = "type 'local' requires 'command'"
        elif entry.get("type") == "remote" and not entry.get("url"):
            reason = "type 'remote' requires 'url'"
        if reason:
            sys.stderr.write("[WARN] skipping mcp.%s: %s\n" % (name, reason))
        else:
            result[name] = entry
    return result


def build_config(project, user_dir, profile):
    base = base_config(project, profile)
    user = load_user_config(user_dir)
    merged = dict(base)
    if isinstance(user, dict):
        for key, value in user.items():
            if key == "instructions":
                continue
            if key == "mcp":
                merged["mcp"] = merge_mcp(merged.get("mcp") or {}, value)
            else:
                merged[key] = deep_merge(merged.get(key), value)
    merged["mcp"] = validate_mcp(merged.get("mcp") or {})
    merged["instructions"] = assemble_instructions(
        base["instructions"], user, project
    )
    return merged, user


def _unescape_mount(value):
    return re.sub(r"\\([0-7]{3})", lambda match: chr(int(match.group(1), 8)), value)


def _linux_filesystem_type(path):
    target = os.path.realpath(path)
    best_len = -1
    fstype = None
    try:
        with open("/proc/mounts", "r", encoding="utf-8", errors="replace") as handle:
            lines = handle.readlines()
    except OSError:
        return None
    for line in lines:
        parts = line.split()
        if len(parts) < 3:
            continue
        mount_point = _unescape_mount(parts[1])
        matched = target == mount_point or (
            mount_point == "/" or target.startswith(mount_point.rstrip("/") + "/")
        )
        if matched and len(mount_point) > best_len:
            best_len = len(mount_point)
            fstype = parts[2]
    return fstype


def _darwin_filesystem_type(path):
    target = os.path.realpath(path)
    try:
        output = subprocess.run(
            ["mount"], capture_output=True, text=True, timeout=5
        ).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    best_len = -1
    fstype = None
    for line in output.splitlines():
        match = re.search(r" on (.+) \(([^,)]+)", line)
        if not match:
            continue
        mount_point = match.group(1)
        if target == mount_point or target.startswith(mount_point.rstrip("/") + "/"):
            if len(mount_point) > best_len:
                best_len = len(mount_point)
                fstype = match.group(2)
    return fstype


def filesystem_type(path):
    if is_windows():
        return None
    if sys.platform == "darwin":
        return _darwin_filesystem_type(path)
    return _linux_filesystem_type(path)


def prepare_cache_dir(project):
    """Keep .kilo-cache local, except on NFS/9p where it moves to /tmp."""
    cache = join(project, ".kilo-cache")
    if is_windows() or filesystem_type(project) not in REMOTE_CACHE_FS:
        return cache
    user = re.sub(r"[^A-Za-z0-9._-]", "_", os.environ.get("USER") or getpass.getuser())
    user = user or "user"
    digest = hashlib.sha256(os.path.abspath(project).encode("utf-8")).hexdigest()[:16]
    base = join("/tmp", user)
    target = join(base, "kilo-cache-" + digest)
    os.makedirs(target, exist_ok=True)
    try:
        os.chmod(base, 0o700)
    except OSError:
        pass
    if os.path.islink(cache):
        if os.path.normcase(os.path.realpath(cache)) == os.path.normcase(
            os.path.realpath(target)
        ):
            return cache
        os.unlink(cache)
    elif os.path.isdir(cache):
        shutil.rmtree(cache)
    elif os.path.lexists(cache):
        os.remove(cache)
    try:
        os.symlink(target, cache, target_is_directory=True)
    except OSError as exc:
        sys.stderr.write("[WARN] could not link .kilo-cache to %s: %s\n" % (target, exc))
        os.makedirs(cache, exist_ok=True)
    return cache


def write_if_changed(path, text):
    data = text.encode("utf-8")
    try:
        with open(path, "rb") as handle:
            if handle.read() == data:
                return False
    except OSError:
        pass
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(data)
    return True


def copy_if_changed(source, target):
    try:
        with open(source, "rb") as handle:
            data = handle.read()
    except OSError:
        return False
    try:
        with open(target, "rb") as handle:
            if handle.read() == data:
                return False
    except OSError:
        pass
    parent = os.path.dirname(target)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(target, "wb") as handle:
        handle.write(data)
    return True


def isolated_env_md():
    if is_windows():
        return """# Isolated Toolchain PATH Rules (Windows)

Kilo Code Agent shells do not inherit `terminal.integrated.env.windows` and VS Code's single-instance IPC drops the PATH injected by launcher scripts. Before running any terminal command that invokes `python`, `llvm-*`, `cppcheck`, `jq`, `ast-grep`, `jadx`, or `binwalk` (when available), prepend the kit environment directories to `$env:PATH` (or call the executables directly from these directories).

```powershell
$env:PATH = "KIT_DIR_PLACEHOLDER\\env;KIT_DIR_PLACEHOLDER\\env\\Library\\bin;KIT_DIR_PLACEHOLDER\\env\\Scripts;KIT_DIR_PLACEHOLDER\\opt\\jadx\\bin;$env:PATH"
```

Or invoke tools directly:
- `KIT_DIR_PLACEHOLDER\\env\\python.exe`
- `KIT_DIR_PLACEHOLDER\\env\\Library\\bin\\llvm-objdump.exe`
- `KIT_DIR_PLACEHOLDER\\env\\Library\\bin\\cppcheck.exe`
- `KIT_DIR_PLACEHOLDER\\opt\\jadx\\bin\\jadx.bat`
- `KIT_DIR_PLACEHOLDER\\env\\Scripts\\binwalk.exe` (if installed)
- `gojq` is available as `KIT_DIR_PLACEHOLDER\\env\\Library\\bin\\gojq.exe`; POSIX users use `jq` instead.
""".replace("KIT_DIR_PLACEHOLDER", KIT_INTERNAL)
    return """# Isolated Toolchain PATH Rules (Linux / macOS)

Kilo Code Agent shells do not inherit `terminal.integrated.env.linux` (or `terminal.integrated.env.osx`) and VS Code's single-instance IPC drops the PATH injected by launcher scripts. Before running any terminal command that invokes `python`, `llvm-*`, `cppcheck`, `jq`, `ast-grep`, `jadx`, or `binwalk` (when available), prepend the kit environment directory to `PATH` (or call the executables directly from this directory).

```bash
export PATH="KIT_DIR_PLACEHOLDER/env/bin:KIT_DIR_PLACEHOLDER/opt/jadx/bin:$PATH"
```

Or invoke tools directly:
- `KIT_DIR_PLACEHOLDER/env/bin/python`
- `KIT_DIR_PLACEHOLDER/env/bin/llvm-objdump`
- `KIT_DIR_PLACEHOLDER/env/bin/cppcheck`
- `KIT_DIR_PLACEHOLDER/opt/jadx/bin/jadx`
- `KIT_DIR_PLACEHOLDER/env/bin/binwalk` (if installed)
- `jq` and `ast-grep` are available under `KIT_DIR_PLACEHOLDER/env/bin`; Windows uses `gojq` instead of `jq`.
""".replace("KIT_DIR_PLACEHOLDER", KIT_INTERNAL)


def workspace_doc(profile):
    if is_windows():
        path_value = "%s;%s;%s;%s;%s;${env:PATH}" % (
            join(KIT_INTERNAL, "bin", "win-64"),
            join(KIT_INTERNAL, "opt", "jadx", "bin"),
            join(KIT_INTERNAL, "env"),
            join(KIT_INTERNAL, "env", "Scripts"),
            join(KIT_INTERNAL, "env", "Library", "bin"),
        )
        key = "terminal.integrated.env.windows"
        cache = "${workspaceFolder}\\.kilo-cache\\cache"
        data = "${workspaceFolder}\\.kilo-cache\\data"
    else:
        path_value = "%s:%s:%s:${env:PATH}" % (
            join(KIT_INTERNAL, "bin", platform_key()),
            join(KIT_INTERNAL, "opt", "jadx", "bin"),
            join(KIT_INTERNAL, "env", "bin"),
        )
        key = (
            "terminal.integrated.env.osx"
            if sys.platform == "darwin"
            else "terminal.integrated.env.linux"
        )
        cache = "${workspaceFolder}/.kilo-cache/cache"
        data = "${workspaceFolder}/.kilo-cache/data"
    env_map = {
        "PATH": path_value,
        "JADX_OPTS": os.environ.get("JADX_OPTS") or "-Xmx4g",
        "XDG_CACHE_HOME": cache,
        "XDG_DATA_HOME": data,
    }
    if profile == "full":
        ghidra = join(KIT_INTERNAL, "opt", "ghidra")
        if os.path.isdir(ghidra):
            env_map["GHIDRA_INSTALL_DIR"] = ghidra
            env_map["JAVA_HOME"] = java_home()
    return {"folders": [{"path": "."}], "settings": {key: env_map}}


def sync_rules(project, profile, changed):
    rules_dir = join(project, ".kilo", "rules")
    if copy_if_changed(
        join(KIT_INTERNAL, "rules", "embedded-core.md"),
        join(rules_dir, "embedded-core.md"),
    ):
        changed.append(".kilo/rules/embedded-core.md")
    rea_source = join(KIT_INTERNAL, "rules", "re-tools.md")
    rea_target = join(rules_dir, "re-tools.md")
    if profile == "full" and os.path.isfile(rea_source):
        if copy_if_changed(rea_source, rea_target):
            changed.append(".kilo/rules/re-tools.md")
    elif os.path.isfile(rea_target):
        os.remove(rea_target)
    if write_if_changed(join(rules_dir, "isolated-env.md"), isolated_env_md()):
        changed.append(".kilo/rules/isolated-env.md")


def sync_workspace(project, profile, changed):
    text = json.dumps(workspace_doc(profile), indent=4) + "\n"
    if write_if_changed(join(project, "kilo.code-workspace"), text):
        changed.append("kilo.code-workspace")


def sync_git_exclude(project):
    git_info = join(project, ".git", "info")
    if not os.path.isdir(git_info):
        return
    exclude = join(git_info, "exclude")
    try:
        with open(exclude, "r", encoding="utf-8-sig", errors="replace") as handle:
            content = handle.read()
    except OSError:
        content = ""
    if MARKER in content:
        return
    prefix = "" if (not content or content.endswith("\n")) else "\n"
    block = (
        prefix
        + MARKER
        + "\n"
        + "\n".join(EXCLUDE_ENTRIES)
        + "\n"
        + END_MARKER
        + "\n"
    )
    with open(exclude, "a", encoding="utf-8", newline="\n") as handle:
        handle.write(block)


def cmd_sync():
    project = os.path.abspath(os.getcwd())
    if is_inside_kit(project):
        return 0
    if not os.access(project, os.W_OK):
        return 0
    profile = active_profile()
    try:
        config, user = build_config(project, resolve_user_dir(), profile)
    except ConfigError as exc:
        sys.stderr.write("[ERROR] %s\n" % exc)
        return 2

    # Kilo Code loads .kilo/rules automatically, so only user and hybrid
    # instructions go into .kilo/kilo.jsonc. OpenCode still needs them spelled out.
    kilo_config = dict(config)
    kilo_instructions = assemble_instructions([], user, project)
    if kilo_instructions:
        kilo_config["instructions"] = kilo_instructions
    else:
        kilo_config.pop("instructions", None)
    kilo_config.setdefault("$schema", "https://app.kilo.ai/config.json")

    kilo_text = json.dumps(kilo_config, indent=4, sort_keys=True) + "\n"
    opencode = dict(config)
    opencode["$schema"] = "https://opencode.ai/config.json"
    opencode_text = json.dumps(opencode, indent=4, sort_keys=True) + "\n"

    changed = []
    try:
        cache = prepare_cache_dir(project)
        for name in ("cbm", "cfg"):
            os.makedirs(join(cache, name), exist_ok=True)
        # POSIX runtime sockets live outside the project to stay under sun_path.
        cbm_runtime_dir(project)
        if write_if_changed(join(project, ".kilo", "kilo.jsonc"), kilo_text):
            changed.append(".kilo/kilo.jsonc")
        if write_if_changed(join(cache, "opencode.json"), opencode_text):
            changed.append(".kilo-cache/opencode.json")
        sync_rules(project, profile, changed)
        sync_workspace(project, profile, changed)
        sync_git_exclude(project)
    except OSError:
        return 0

    if changed:
        sys.stdout.write("[OK] synced: %s\n" % ", ".join(changed))
    return 0


def cmd_hybrid(args):
    project = os.path.abspath(os.getcwd())
    if is_inside_kit(project):
        return 0
    if not os.access(project, os.W_OK):
        return 0
    values = [item for item in args if item]
    host = values[0] if len(values) >= 1 else "buildbox"
    remote = values[1] if len(values) >= 2 else "~/project"
    target = join(project, ".kilo-hybrid.md")
    if os.path.isfile(target):
        sys.stdout.write("[OK] .kilo-hybrid.md already exists; left unchanged.\n")
    else:
        text = HYBRID_TEMPLATE.replace("BUILD_HOST", host).replace(
            "REMOTE_PATH", remote
        )
        if write_if_changed(target, text):
            sys.stdout.write(
                "[OK] created .kilo-hybrid.md; edit it to describe your hosts and boards.\n"
            )
    return cmd_sync()


def strip_exclude_block(project):
    git_info = join(project, ".git", "info")
    if not os.path.isdir(git_info):
        return
    exclude = join(git_info, "exclude")
    if not os.path.isfile(exclude):
        return
    with open(exclude, "r", encoding="utf-8-sig", errors="replace") as handle:
        lines = handle.read().splitlines()
    result = []
    skip = False
    for line in lines:
        if line == MARKER:
            skip = True
            continue
        if line == END_MARKER:
            skip = False
            continue
        if not skip:
            result.append(line)
    with open(exclude, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(result).rstrip("\n") + ("\n" if result else ""))


def cmd_runtime_dir():
    project = os.path.abspath(os.getcwd())
    try:
        sys.stdout.write(cbm_runtime_dir(project) + "\n")
    except ConfigError as exc:
        sys.stderr.write("[ERROR] %s\n" % exc)
        return 2
    return 0


def cmd_clean():
    project = os.path.abspath(os.getcwd())
    if is_inside_kit(project):
        sys.stderr.write("[ERROR] refusing to clean the kilo-kit directory itself.\n")
        return 1
    for name in EXCLUDE_ENTRIES + ["kilo.code-workspace", "opencode.json"]:
        target = join(project, name.rstrip("/"))
        if os.path.isdir(target) and not os.path.islink(target):
            shutil.rmtree(target, ignore_errors=True)
        elif os.path.lexists(target):
            try:
                os.remove(target)
            except OSError:
                pass
    strip_exclude_block(project)
    sys.stdout.write("[OK] Project template and caches removed cleanly.\n")
    return 0


def main(argv):
    if len(argv) < 2:
        usage()
        return 1
    command = argv[1]
    if command in ("sync", "apply"):
        return cmd_sync()
    if command in ("hybrid", "apply-hybrid"):
        return cmd_hybrid(argv[2:])
    if command == "runtime-dir":
        return cmd_runtime_dir()
    if command == "clean":
        return cmd_clean()
    usage()
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))