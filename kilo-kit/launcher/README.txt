kilo-kit (Offline-First Embedded AI Development Kit)
====================================================

Quick start
-----------
Windows:
  1. Double-click Start-Kilo.vbs, or open a terminal and run kilo.cmd.
  2. In the project directory, run:
       C:\kilo-kit\kilo-kit\kilo.cmd doctor
       C:\kilo-kit\kilo-kit\kilo.cmd full
       C:\kilo-kit\kilo-kit\kilo.cmd run
     Use "kilo.cmd vscode" to apply the template and open the workspace.

Linux:
  1. Extract the release zip, for example to ~/kilo-kit.
  2. In the project directory, run:
       ~/kilo-kit/kilo-kit/kilo doctor
       ~/kilo-kit/kilo-kit/kilo full
       ~/kilo-kit/kilo-kit/kilo run
     Use "kilo vscode" for VS Code.

macOS:
  1. If macOS blocks the downloaded bundle, run:
       xattr -dr com.apple.quarantine ~/kilo-kit/kilo-kit
  2. Double-click Start-Kilo.command, or in a project directory run:
       ~/kilo-kit/kilo-kit/kilo doctor
       ~/kilo-kit/kilo-kit/kilo full
       ~/kilo-kit/kilo-kit/kilo run

What the commands do
--------------------
  doctor  Show the active profile, environment readiness, bundled clang, and MCP paths.
  full    Extract the full profile (adds clang, LLVM, Node, JDK 25, Ghidra, and REA).
  core    Switch to the core profile (smaller environment without RE tools).
  apply   Run _internal/kilo-tpl apply (or _internal/kilo-tpl.ps1 apply) to write the
          project template: .kilo/kilo.jsonc, .kilo-cache/opencode.json, and rules.
  run     Apply the template and launch the upstream OpenCode CLI.
  vscode  Apply the template and open kilo.code-workspace in VS Code.
  clean   Remove generated project files and caches.

MCP servers
-----------
  cbm   Enabled by default. Indexes the project under .kilo-cache/cbm and .kilo-cache/cbm-rt.
  rea   Disabled by default. Enable it only for deep Ghidra/JDK 25 reverse engineering,
        then set "enabled": false again. The first binary_session call may need one retry
        while the Java probe warms up.

Bundled clang
-------------
  The full profile includes clang 23.1.6 for -fsyntax-only, -E, and native or cross-target
  -c/-S output. Inspect .o/.s files with llvm-objdump and Ghidra. On Windows, linking a full
  .exe is optional; -c is sufficient for isolated ABI and structure-offset checks.

Isolation
---------
  All dependencies, licenses, and internal scripts are isolated under "_internal/".
  Delete the "kilo-kit" folder to uninstall with no system trace.
