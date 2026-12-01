kilo-kit (Offline-First Embedded AI Development Kit)
====================================================

Quick start (zero config)
-------------------------
Windows:
  1. Extract the zip, for example to C:\kilo-kit.
  2. Open a terminal in your project and run:
       C:\kilo-kit\kilo-kit\kilo.cmd run
     Double-click Start-Kilo.vbs for the GUI launcher instead.
  3. Complete the normal interactive login on first use. Credentials are
     stored in C:\kilo-kit\kilo-kit\user\data and reused in every project.

Linux / WSL2:
  1. Extract with native unzip into the Linux filesystem, for example
     ~/dev/kilo-kit. Do not run the kit from 9p/NFS/SMB (for example /mnt/c).
  2. In the project directory, run:
       ~/dev/kilo-kit/kilo-kit/kilo run
     Projects on /mnt/c or NFS get .kilo-cache linked to
     /tmp/$USER/kilo-cache-<hash> automatically.

macOS:
  1. If macOS blocks the downloaded bundle, run:
       xattr -dr com.apple.quarantine ~/kilo-kit/kilo-kit
  2. Double-click Start-Kilo.command, or in a project directory run:
       ~/kilo-kit/kilo-kit/kilo run

Every launch resolves the personal space, isolates Kilo/OpenCode auth and
state under user/data, imports user/.env, and syncs the project template
before starting. There is no manual apply step.

Personal space
--------------
  user/.env     Any KEY=VALUE API keys. No vendor allow-list. Host terminal
                variables always win. Start from templates/user.env.example.
  user/config.json  Optional model, provider, permission, and private MCP
                overrides. Start from templates/user-config.example.json.
                MCP objects deep-merge, so {"mcp":{"rea":{"enabled":true}}}
                is enough; incomplete entries warn and are skipped.
  user/data/    Native login/state caches, shared across all projects.
  Set KILO_USER_DIR to keep the whole personal space in another fixed folder.

Commands
--------
  doctor  Show the active profile, user dir, environment readiness, bundled
          clang, and MCP paths.
  full    Extract the full profile (adds clang, LLVM, Node, JDK 25, Ghidra, jadx, REA).
  core    Switch to the core profile (smaller environment without RE tools).
  run     Sync the template and launch the upstream OpenCode CLI.
  vscode  Sync the template and open kilo.code-workspace in VS Code.
  hybrid  Create .kilo-hybrid.md (plain-Markdown remote host/board notes),
          then sync. Existing notes are never overwritten.
  clean   Remove generated project files and caches. user/ and
          .kilo-hybrid.md are preserved.

  Low-level sync is also available: _internal/kilo-tpl sync (or
  _internal\kilo-tpl.ps1 sync). "apply" is kept as an alias.

Hybrid mode
-----------
  Run "kilo hybrid" (or _internal/kilo-tpl hybrid) in a project, then edit
  .kilo-hybrid.md to describe the remote build host (SSH) and the Linux or
  Android boards (SSH/ADB). Pull remote .ko/.so/firmware into
  .kilo-cache/remote/ before local rea/llvm-* analysis.

MCP servers
-----------
  cbm   Enabled by default. Indexes the project under .kilo-cache/cbm. On POSIX the daemon
        socket dir stays outside the project: Linux uses $XDG_RUNTIME_DIR/kc/<hash8> or
        /tmp/kc-<uid>/<hash8>; macOS uses /tmp/kc-<uid>/<hash8>. Windows keeps .kilo-cache/cbm-rt.
  rea   Disabled by default. Enable only for deep Ghidra/JDK 25 work from oc /mcp or
        user/config.json, then disable it. The first rea_binary_session call may need
        one retry while the Java probe warms up.
        Start ELF triage with llvm-readelf, llvm-nm, and llvm-objdump; use rea for C
        pseudocode, structure offsets, vtable, or stripped functions (Linux/WSL2/macOS).
        Never retry fatal rea errors; fix parameter/state errors and retry at most once.

Bundled clang
-------------
  The full profile includes clang 23.1.6 for -fsyntax-only, -E, and native or cross-target
  -c/-S output. Inspect .o/.s files with llvm-objdump and Ghidra. On Windows, linking a full
  .exe is optional; -c is sufficient for isolated ABI and structure-offset checks.

jadx
----
  The full profile bundles jadx 1.5.7 (no JRE) under _internal/opt/jadx. Run "jadx" or
  "jadx.bat" for APK/DEX decompilation; JADX_OPTS defaults to -Xmx4g. jadx uses the full
  profile JDK 25. No proprietary Google platform-tools/adb binary is bundled.

Ghidra
------
  The osx-arm64 build ships a native macOS arm64 Ghidra decompiler; Apple Silicon
  users get decompilation without Rosetta.

Isolation
---------
  All dependencies, licenses, internal scripts, and templates live under the kit folder.
  Personal data is limited to user/. Delete the kit folder to uninstall with no system trace.