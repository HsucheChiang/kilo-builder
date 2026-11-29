# Reverse Engineering Workflow Rules (Full Profile)

## 1. CLI-First Triage (Low Context Overhead)
- For quick symbol inspection, ELF section/GOT/PLT analysis, or diffing two vendor `.so`/`.ko` binaries, prefer lightweight CLI tools and Python scripts (`pyelftools`, `lief`, `capstone`, `llvm-objdump`, `llvm-readelf`, `llvm-nm`, `${CROSS_COMPILE}objdump`) over launching heavy decompilers.
- For firmware image inspection and extraction (`.bin`, `.img`, SquashFS, CPIO, DTB), use `binwalk` in the terminal (available on Linux/macOS). Note: `binwalk` is v3 (Rust rewrite); check `binwalk --help` before passing legacy v2 flags.

## 2. Enabling the `rea` MCP Server
- The `rea` MCP server is **disabled by default** in `.kilo/kilo.jsonc` (`"enabled": false`) to preserve the model context window. Do not enable it for routine coding tasks.
- When a task genuinely requires deep decompilation or cross-reference tracing on a stripped binary, enable `rea` in Kilo Code under **Agent Behaviour -> MCP Servers** (or by setting `"enabled": true` in `.kilo/kilo.jsonc`), complete the analysis, then set it back to `false` immediately afterward.
- First-run warm-up: `rea-agents@6.10.1` uses a hard-coded 5,000 ms Java probe timeout. The first `binary_session` after a cold start can report `runtime_unavailable` / "Update JAVA_HOME..." even when JDK 25 is configured; retry once. Warm runs complete in well under a second. There is no supported environment override for this probe.
- The upstream OpenCode CLI uses the separate cached config `.kilo-cache/opencode.json`; do not create or edit `.kilocode/mcp.json` or a root `opencode.json`.

## 3. REA Tool Usage (`rea-agents@6.10.1`)
- Always start a session with `binary_session` to confirm the analysis engine and JDK 25+ are ready.
- Open a target binary with `open_binary` before calling analysis tools, and release it with `close_binary` when done.
- Common tools for this workflow:
  - `binary_session` - Check engine/JDK readiness.
  - `open_binary` / `close_binary` - Manage the loaded binary.
  - `binary_overview` - Get a high-level summary of the binary.
  - `analyze_function` - Decompile or analyze a specific function.
  - `xrefs` - Follow cross-references to or from an address/symbol.
  - `inspect_binary_layout` - Inspect segments, sections, and memory layout.
  - `inspect_artifact` - Inspect supporting artifacts such as embedded resources, certificates, or metadata.
- Prefer exact addresses or symbol names in REA tool calls, and always verify decompiler output against the disassembly when the result is security-critical.
- Platform support: on Windows, local `rea` Ghidra supports native PE and DOS MZ binaries. To decompile Linux/Android ELF (`.so`/`.o`) binaries, run `rea` on Linux or use hybrid mode.

## 4. Bundled clang (Full Profile)
- `clang` is bundled in the isolated environment (`_internal/env/bin/clang` on Linux/macOS; `_internal\env\Library\bin\clang.exe` on Windows). Use it for syntax/type checks (`-fsyntax-only`), macro expansion (`-E`), and native or cross-target code generation without relying on host compilers.
- For cross-target ABI and structure-offset validation, compile to an object or assembly file, for example:
  `clang --target=aarch64-linux-android -O2 -c input.c -o input.o`
  `clang --target=aarch64-linux-android -O2 -S input.c -o input.s`
  Inspect the result with `llvm-objdump -d` and load the object into Ghidra for ABI / structure-offset comparison.
- On Windows without a host MSVC/SDK, producing a linked `.exe` is not required; use `-c` to emit an object file and validate it in isolation.
- Prefer `llvm-objdump` for disassembly and section inspection before loading artifacts into Ghidra.

## 5. LIEF Path Handling on Windows
- On Windows, `lief.parse(str_path)` returns `None` for non-ASCII paths. Always pass a binary file object (`open(path, "rb")`) or `bytes` (`list(Path(path).read_bytes())`) instead.

### Remote Binary Analysis Rule (Hybrid Mode)

- Never pass a remote path to local `rea` (Ghidra) or local `llvm-*`/`objdump` tools. They cannot open an SSH or ADB path and will hang or fail.
- Pull the artifact into the local quarantine directory first: `scp <host>:<remote-module.ko> .kilo-cache/remote/` for Linux SSH targets, or `adb pull <remote-lib.so> .kilo-cache/remote/` for Android boards.
- Analyze only the pulled copy under `.kilo-cache/remote/`, and re-pull after every rebuild so the local copy never goes stale.
- Keep remote-side actions (build, `insmod`, `dmesg`, `logcat`) on the remote host; the local `rea`/`clang`/`llvm-*` tools work exclusively on files already pulled into `.kilo-cache/remote/`.
