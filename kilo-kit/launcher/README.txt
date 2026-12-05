kilo-kit (Offline-First Embedded AI Development Kit)
====================================================

Quick start (zero config)
-------------------------
The Windows release is larger than 2 GiB and is published as two parts.
Reassemble it before extraction:

  PowerShell:
    $out = [IO.File]::Create("$PWD\kilo-kit-win-64.zip")
    foreach ($part in ".001", ".002") {
        $in = [IO.File]::OpenRead("$PWD\kilo-kit-win-64.zip$part")
        $in.CopyTo($out); $in.Dispose()
    }
    $out.Dispose()

  Command Prompt:
    copy /b kilo-kit-win-64.zip.001 + kilo-kit-win-64.zip.002 kilo-kit-win-64.zip

  macOS / Linux:
    cat kilo-kit-win-64.zip.001 kilo-kit-win-64.zip.002 > kilo-kit-win-64.zip

  With 7-Zip, open kilo-kit-win-64.zip.001 and choose Extract; 7-Zip joins
  the .002 part automatically. Verify the joined file against SHA256SUMS.txt.
  The complete kilo-kit-win-64.zip is also published for direct download.

Windows:
  1. Extract the joined zip, for example to C:\kilo-kit.
  2. Open a terminal in your project and run:
       C:\kilo-kit\kilo-kit\kilo.cmd run
     Double-click Start-Kilo.vbs for the GUI launcher instead.
  3. Complete the normal interactive login on first use. Credentials are
     stored in C:\kilo-kit\kilo-kit\user\data and reused in every project.

Linux / WSL2:
  1. Extract the matching platform zip with native unzip into the Linux
     filesystem, for example ~/dev/kilo-kit. Do not run the kit from 9p, NFS,
     or SMB (for example /mnt/c).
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
  user/.env        Any KEY=VALUE API keys. No vendor allow-list. Host terminal
                   variables always win. Start from templates/user.env.example.
  user/config.json Optional model, provider, permission, and private MCP
                   overrides. Start from templates/user-config.example.json.
                   MCP objects deep-merge, so {"mcp":{"rea":{"enabled":true}}}
                   is enough; incomplete entries warn and are skipped.
  user/data/       Native login/state caches, shared across all projects.
  Set KILO_USER_DIR to keep the whole personal space in another fixed folder.

Commands
--------
  doctor  Show the active profile, user dir, environment readiness, bundled
          clang, and MCP paths.
  full    Extract the full profile (adds clang, LLVM, LLDB, Zig, CMake,
          Ninja, zstd, lz4, YARA, Construct, clang-tidy/format, Node,
          JDK 25, Ghidra, jadx, and REA).
  core    Switch to the core profile (smaller environment without RE tools).
  run     Sync the template and launch the upstream OpenCode CLI v2.4.3.
  vscode  Prepare the VS Code workspace and configuration. On Windows this
          opens kilo.code-workspace automatically; on Unix, open it in VS Code.
  hybrid  Create .kilo-hybrid.md (plain-Markdown remote host/board notes),
          then sync. Existing notes are never overwritten.
  clean   Remove generated project files and caches. user/ and
          .kilo-hybrid.md are preserved.

  Low-level sync is also available: _internal/kilo-tpl sync (or
  _internal\kilo-tpl.ps1 sync). "apply" is kept as an alias.

Interactive launcher menu
-------------------------
Run the launcher without arguments to open an interactive menu.

Linux / macOS:
  Run "kilo" with no arguments. The terminal UI opens. Double-clicking
  Start-Kilo.command asks for a project folder and opens the same terminal UI.

  [1] Launch the interactive OpenCode CLI (initialize + sync first)
  [2] Prepare the VS Code workspace and configuration
  [3] Create or refresh .kilo-hybrid.md
  [4] Switch the toolset between CORE and FULL
  [5] Run Doctor
  [6] Clean generated files from the current project
  [0] Exit

Windows:
  Double-click Start-Kilo.vbs, or run kilo.cmd with no arguments, to open the
  GUI launcher. It provides a project-folder selector with recent history,
  an Enable FULL Profile checkbox, Hybrid Mode fields for SSH host and remote
  path, and buttons for Start VS Code (Kilo Code), Launch OpenCode (CLI),
  Doctor, and Clean. Closing the window exits the launcher.

  Every action is also available as a subcommand: run, vscode,
  hybrid [host] [path], core, full, doctor, and clean. apply-hybrid is an
  alias for hybrid.

Switching profiles (core vs full)
---------------------------------
Use the launcher menu or a direct command:

  Windows:
    kilo.cmd full
    kilo.cmd core

  Linux / macOS:
    kilo full
    kilo core

Switch profiles from the Linux/macOS menu with option [4], or from the
Windows GUI by toggling Enable FULL Profile before starting a project. The
active profile is stored in _internal/.active-profile.

Switching is idempotent. The launcher reuses an already extracted environment
and replaces only _internal/env when the requested profile differs. Personal
data under user/ (API keys, config.json, and login state) is always preserved.
The first switch to full extracts Ghidra, jadx, clang, llvm-tools, lldb, zig,
cmake, ninja, zstd, lz4, clang-tidy/format, Node.js, OpenJDK, and REA, so it
takes longer and uses more disk space. Switching back to core extracts the
smaller environment.

Confirm the active profile with "kilo doctor" (Linux/macOS) or
"kilo.cmd doctor" (Windows).

Where to run commands
---------------------
Use the kit root for global setup and project folders for project work.

Kit-level setup and diagnostics:

  Linux / macOS:
    cd "$HOME/kilo-kit/kilo-kit"
    ./kilo full
    ./kilo core
    ./kilo doctor
    ./kilo                 # interactive terminal menu

  Windows:
    Set-Location C:\kilo-kit\kilo-kit
    .\kilo.cmd full
    .\kilo.cmd core
    .\kilo.cmd doctor
    .\kilo.cmd             # GUI launcher

  Start-Kilo.command and Start-Kilo.vbs are double-clickable kit-level
  launchers; they prompt for a project folder and then open the menu.

Project-level commands (run from the target project)
----------------------------------------------------
All project commands must run from the project folder. That is how the
launcher knows where to create .kilo/, .kilo-cache/, and kilo.code-workspace.
Set KIT once, then choose one primary workflow.

Primary daily workflows: choose one

  Option A - Terminal CLI (run):
    Starts the interactive OpenCode CLI in the current project. It initializes
    the environment if needed, runs sync, and then opens the CLI.

    Linux / macOS:
      KIT="$HOME/kilo-kit/kilo-kit"
      cd /path/to/project
      "$KIT/kilo" run

    Windows:
      $Kit = "C:\kilo-kit\kilo-kit"
      Set-Location C:\path\to\project
      & "$Kit\kilo.cmd" run

  Option B - VS Code (vscode):
    Prepares the VS Code workspace and configuration, then runs sync. Windows
    also opens kilo.code-workspace automatically. On Linux and macOS, open
    kilo.code-workspace in VS Code after the command finishes.

    Linux / macOS:
      KIT="$HOME/kilo-kit/kilo-kit"
      cd /path/to/project
      "$KIT/kilo" vscode
      # Then open kilo.code-workspace in VS Code.

    Windows:
      $Kit = "C:\kilo-kit\kilo-kit"
      Set-Location C:\path\to\project
      & "$Kit\kilo.cmd" vscode

Optional project setup and maintenance commands

  These are independent tools, not steps in a sequence.

  sync - refresh project configuration without launching anything
    sync connects the current project folder to your kilo-kit installation. It
    generates or updates .kilo/kilo.jsonc for VS Code, .kilo-cache/opencode.json
    for the OpenCode CLI, kilo.code-workspace, and .kilo/rules/ with
    embedded-core.md, re-tools.md (in the full profile), and isolated-env.md.
    It also merges user/config.json and .kilo-hybrid.md into the generated
    configuration. On WSL2 /mnt/c, NFS, or 9p projects, it links .kilo-cache to
    /tmp/$USER/kilo-cache-<hash> so the cache stays on a native filesystem.

    run and vscode already run sync automatically. Run sync by itself only when
    you want to refresh project configuration without starting the CLI or VS
    Code, such as after editing user/config.json or switching profiles.

    Linux / macOS:
      KIT="$HOME/kilo-kit/kilo-kit"
      cd /path/to/project
      "$KIT/_internal/kilo-tpl" sync

    Windows:
      $Kit = "C:\kilo-kit\kilo-kit"
      Set-Location C:\path\to\project
      & "$Kit\_internal\kilo-tpl.ps1" sync

  hybrid - create remote build notes for this project
    Creates a starter .kilo-hybrid.md in the project root for documenting
    remote SSH build servers, Linux boards, or Android devices. It is safe to
    commit, never overwrites an existing file, and then runs sync.

    Linux / macOS:
      KIT="$HOME/kilo-kit/kilo-kit"
      cd /path/to/project
      "$KIT/kilo" hybrid

    Windows:
      $Kit = "C:\kilo-kit\kilo-kit"
      Set-Location C:\path\to\project
      & "$Kit\kilo.cmd" hybrid

  clean - reset kit-generated files in this project
    Deletes .kilo/, .kilo-cache/, kilo.code-workspace, .kilo-hybrid.env,
    .kilocode/, .kilocodeignore, and any legacy root opencode.json from the
    current project. Source code, .kilo-hybrid.md, and the shared personal
    space in kilo-kit/user/ are left untouched.

    Linux / macOS:
      KIT="$HOME/kilo-kit/kilo-kit"
      cd /path/to/project
      "$KIT/kilo" clean

    Windows:
      $Kit = "C:\kilo-kit\kilo-kit"
      Set-Location C:\path\to\project
      & "$Kit\kilo.cmd" clean

  Do not run run, vscode, hybrid, sync, and clean one after another. Choose
  run or vscode for daily work, and use sync, hybrid, or clean only for the
  specific maintenance task you need.

Toolchain reference
-------------------
  rg / fd            Fast text search and file discovery (all platforms).
  ast-grep (sg)      Syntax-aware structural search and rewrites (all).
  jq                 JSON queries on Linux and macOS.
  gojq               jq-compatible JSON queries on Windows.
  jadx / jadx.bat    APK/DEX/JAR decompilation (full profile; JADX_OPTS=-Xmx4g).
  pyelftools         Python ELF parsing (full profile).
  capstone           Python disassembly library (full profile).
  lief               Python ELF/PE/Mach-O parsing library (full profile).
  llvm-readelf/nm/objdump
                     ELF inventory, symbols, and disassembly (full).
  clang              Syntax checks and native/cross-target object output (full).
  clang-tidy/format  Deep C/C++ analysis and source formatting (full).
  lldb               Batch-mode native debugging and core-dump analysis (full).
  zig                Self-contained C/C++ cross-compiler (full).
  cmake / ninja      Build-system generation and fast parallel builds (full).
  zstd / lz4         Zstandard and LZ4 compression/decompression (full).
  yara-python        YARA binary pattern scanning from Python (full).
  construct          Declarative binary header and protocol parsing (full).
  binwalk            Firmware inspection and extraction (Linux/macOS full).
  dtc                Device-tree source/blob inspection (Linux/macOS full).
  OpenBLAS           BSD-3-Clause BLAS/LAPACK library on Windows.
  cbm                Project code graph through MCP (all).
  rea                Ghidra decompilation and xrefs through MCP (full).
  adb                Not bundled. Use the adb from your system Android SDK.

Hybrid mode
-----------
  Run "kilo hybrid" (or _internal/kilo-tpl hybrid) in a project, then edit
  .kilo-hybrid.md to describe the remote build host (SSH) and the Linux or
  Android boards (SSH/ADB). Pull remote .ko/.so/firmware into
  .kilo-cache/remote/ before local rea/llvm-* analysis. ADB is not bundled;
  use a system Android SDK installation when you need it.

OpenCode CLI and VS Code
------------------------
kilo-kit supports two independent interfaces. They share project configuration
and toolchain paths, but you do not need to run both.

OpenCode CLI:
  The bundled terminal agent is _internal/bin/<platform>/opencode (v2.4.3).
  It reads .kilo-cache/opencode.json.

  kilo run (Linux/macOS) or kilo.cmd run (Windows) is the standard command. It
  initializes the environment if needed, runs sync, and starts an interactive
  CLI session.

  _internal/oc (Linux/macOS) or _internal\oc.ps1 (Windows) is the direct
  pass-through wrapper for upstream subcommands such as "oc mcp list". It still
  imports user/.env, isolates XDG state, and runs sync.

VS Code Kilo Code extension:
  Install the extension separately in VS Code, or on the Remote-SSH host. The
  kit supplies .kilo/kilo.jsonc, .kilo/rules/, and kilo.code-workspace; it does
  not bundle the extension.

Using VS Code Kilo Code only (without the CLI):

  1. Run kilo doctor (Linux/macOS) or kilo.cmd doctor (Windows) to confirm the
     kit environment and profile. Then confirm Kilo Code in VS Code's
     Extensions view. The Windows GUI launcher's Doctor button also reports
     whether the extension is installed.

  2. In the target project, run kilo.cmd vscode on Windows (it syncs and opens
     VS Code automatically) or kilo vscode on Linux/macOS. On Windows you can
     also use Start-Kilo.vbs, select the project, and click Start VS Code.

  3. Open kilo.code-workspace, not the bare project folder. Use
     "code kilo.code-workspace" or File -> Open Workspace from File. The
     workspace gives the integrated terminal and Kilo Code the isolated PATH,
     JAVA_HOME, GHIDRA_INSTALL_DIR (full profile), and JADX_OPTS values.

  4. Open the Kilo Code sidebar and start working. No terminal CLI is needed.

  user/.env is imported automatically by kilo run and oc. VS Code inherits
  environment variables from the shell or desktop session that launched it; set
  provider keys there, or configure providers in user/config.json or the Kilo
  Code UI.

MCP servers
-----------
  cbm   Enabled by default. Indexes the project under .kilo-cache/cbm and
        excludes opt/ through .cbmignore. On POSIX the daemon socket dir stays
        outside the project: Linux uses $XDG_RUNTIME_DIR/kc/<hash8> or
        /tmp/kc-<uid>/<hash8>; macOS uses /tmp/kc-<uid>/<hash8>. Windows keeps
        .kilo-cache/cbm-rt.
  rea   Disabled by default. Enable only for deep Ghidra/JDK 25 work from
        oc /mcp or user/config.json, then disable it. The first
        rea_binary_session call may need one retry while the Java probe warms
        up. Start ELF triage with llvm-readelf, llvm-nm, and llvm-objdump; use
        rea for C pseudocode, structure offsets, vtable, or stripped functions
        (Linux/WSL2/macOS). Never retry fatal rea errors; fix parameter/state
        errors and retry at most once.

Bundled clang, lldb, and jadx
-----------------------------
  The full profile includes clang 23.1.6 for -fsyntax-only, -E, and native or
  cross-target -c/-S output. Inspect .o/.s files with llvm-objdump and Ghidra.
  On Windows, linking a full .exe is optional; -c is sufficient for isolated
  ABI and structure-offset checks.

  lldb 22.1.8 (Apache-2.0 WITH LLVM-exception) is bundled for batch-mode
  debugging and core-dump analysis. Always run it as lldb -b -o "..."; the kit
  does not support interactive debugger sessions. When a full rootfs is
  unavailable, use llvm-readelf -n <core> to map NT_FILE segments and follow
  the recovery workflow in .kilo/rules/re-tools.md.

  zig, cmake, and ninja are bundled for cross-compilation and reproducible
  builds. Use zig cc -target <triple> for standalone ARM32/ARM64 Linux test
  binaries or LD_PRELOAD hooks when no host sysroot is available. zstd, lz4,
  and yara-python are available for image compression and binary pattern or
  crypto-constant scanning; see .kilo/rules/re-tools.md.

  clang-tidy and clang-format are bundled with clang-tools. Use
  clang-tidy -p <build-dir> <file> for deeper memory, lifetime, and UB checks
  alongside cppcheck. construct provides declarative binary header and
  protocol parsing instead of manual struct.unpack offsets. pyserial is
  already included in the core profile for non-interactive UART log capture.

  jadx 1.5.7 (no JRE) is under _internal/opt/jadx. Run jadx or jadx.bat for
  APK/DEX decompilation; JADX_OPTS defaults to -Xmx4g. jadx uses the full
  profile JDK 25. No proprietary Google platform-tools or adb binary is bundled.

Ghidra
------
  The osx-arm64 build ships a native macOS arm64 Ghidra decompiler; Apple
  Silicon users get decompilation without Rosetta. Windows ships a native
  Ghidra build for PE and DOS MZ analysis. For ELF decompilation, run rea on
  Linux/WSL2/macOS or pull the artifact and inspect it with llvm-readelf,
  llvm-nm, and llvm-objdump.

Troubleshooting
---------------
  Windows extraction fails:
    Join .001 and .002 first, verify the result against SHA256SUMS.txt, then
    extract with tar.exe, Expand-Archive, or 7-Zip.
  macOS quarantine:
    Run: xattr -dr com.apple.quarantine ~/kilo-kit/kilo-kit
  jq not found on Windows:
    Use gojq instead; it accepts the JSON queries used by the kit.
  adb not found:
    Install Android platform-tools from your system SDK and put adb on PATH.
  jadx out of memory:
    Set JADX_OPTS explicitly, for example JADX_OPTS="-Xmx8g", for large APKs.
  WSL/NFS/SMB:
    Extract the kit into a native Linux filesystem such as ~/dev. Projects may
    stay on /mnt/c, NFS, or SMB because .kilo-cache is relocated automatically.

Licensing and source offer
--------------------------
  See THIRD_PARTY_NOTICES.md, SOURCE_OFFER.md, and licenses/ for complete
  attribution, license texts, and the written source offer. Intel MKL is not
  bundled; Windows BLAS/LAPACK use OpenBLAS.

Isolation
---------
  All dependencies, licenses, internal scripts, and templates live under the
  kit folder. Personal data is limited to user/. Delete the kit folder to
  uninstall with no system trace.
