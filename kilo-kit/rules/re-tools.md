# Reverse Engineering Workflow Rules (Full Profile)

## 1. CLI-first triage

- For quick symbol inspection, ELF section/GOT/PLT analysis, or diffing two vendor `.so`/`.ko` binaries, prefer lightweight CLI tools and Python scripts (`pyelftools`, `lief`, `capstone`, `llvm-objdump`, `llvm-readelf`, `llvm-nm`, `${CROSS_COMPILE}objdump`) before launching a heavy decompiler.
- For firmware image inspection and extraction (`.bin`, `.img`, SquashFS, CPIO, DTB), use `binwalk` in the terminal. On Linux/macOS, `dtc` is bundled for device-tree decompilation.
- For Android APK/DEX/JAR inspection, use `jadx` from `PATH` (`jadx -d <out> <apk>`); `JADX_OPTS` defaults to `-Xmx4g` for large apps.
- For syntax-aware code search and rewrites across sources, use `ast-grep` (`sg`). For JSON configuration or metadata, use `jq` on Linux/macOS and `gojq` on Windows.
- `adb` is not bundled. When a workflow needs Android device access, use the `adb` from your system Android SDK and keep it on `PATH`.

## 2. Enabling the `rea` MCP server

- The `rea` MCP server is disabled by default (`"enabled": false`) to preserve the model context window. Do not enable it for routine coding tasks.
- When a task genuinely requires deep decompilation or cross-reference tracing on a stripped binary, enable `rea` in Kilo Code under Agent Behaviour -> MCP Servers, or set `"enabled": true` in `.kilo/kilo.jsonc`. Complete the analysis, then set it back to `false` immediately.
- First-run warm-up: `rea-agents@6.10.1` uses a hard-coded 5,000 ms Java probe timeout. The first session after a cold start can report `runtime_unavailable` or "Update JAVA_HOME..." even when JDK 25 is configured. The template sets `REA_GHIDRA_STARTUP_TIMEOUT_MS=120000` and a 300000 ms MCP timeout; warm runs complete in well under a second.
- The upstream OpenCode CLI v2.4.3 uses the separate cached config `.kilo-cache/opencode.json`. Do not create or edit `.kilocode/mcp.json` or a project-root `opencode.json`.

## 3. Tiered collaboration and platform guard

- ELF (`.so` / `.ko`): first inventory symbols and call chains with `llvm-readelf`, `llvm-nm`, and `llvm-objdump`. Upgrade to `rea` only for C pseudocode decompilation, structure offsets, `vtable` resolution, or stripped-function recovery (Linux, WSL2, or macOS only).
- Native Windows (`win32`): never call `rea_open_binary` on an ELF target. Use `llvm-tools` directly, or ask the user to switch to WSL2, Linux, or macOS.

## 4. REA tool usage (`rea-agents@6.10.1`)

- Always start a session with `rea_binary_session` to confirm that the analysis engine and JDK 25+ are ready.
- Open a target binary with `rea_open_binary` before calling analysis tools, and release it with `rea_close_binary` when done.
- Common tools for this workflow:
  - `rea_binary_session` - Check engine and JDK readiness.
  - `rea_open_binary` / `rea_close_binary` - Manage the loaded binary.
  - `rea_binary_overview` - Get a high-level summary of the binary.
  - `rea_analyze_function` - Decompile or analyze a specific function.
  - `rea_xrefs` - Follow cross-references to or from an address or symbol.
  - `rea_inspect_binary_layout` - Inspect segments, sections, and memory layout.
  - `rea_inspect_artifact` - Inspect supporting artifacts such as embedded resources, certificates, or metadata.
  - `rea_inspect_native_initializers` - Inspect init and constructor arrays.
- Conditional error circuit breaker:
  - **Fatal (0 retries)**: `"retryable": false`, `target_format_unsupported`, `capability_unavailable`, `provider_unavailable`, or a timeout. Never retry; stop calling that tool and fall back to `llvm-tools` (`llvm-readelf`, `llvm-nm`, `llvm-objdump`) or report the environment limitation.
  - **Parameter or state (max 1 retry)**: only a misspelled symbol name, a nonexistent address, `rea_open_binary` not being called yet, or malformed arguments. Fix the input and retry at most once.
- Prefer exact addresses or symbol names in REA calls, and always verify decompiler output against the disassembly when the result is security-critical.

## 5. Practical pitfalls

- For `.so`, `.ko`, or other ELF binaries, do not call the file reader first. Pass the path directly to `rea_open_binary` or `llvm-*`.
- When calling `rea_inspect_native_initializers` on ELF, omit `architecture`; it is intended for Universal Mach-O and passing it for ELF triggers `invalid_input`.

## 6. Bundled clang (full profile)

- `clang` is bundled in the isolated environment (`_internal/env/bin/clang` on Linux/macOS; `_internal\env\Library\bin\clang.exe` on Windows). Use it for syntax and type checks (`-fsyntax-only`), macro expansion (`-E`), and native or cross-target code generation without relying on host compilers.
- For cross-target ABI and structure-offset validation, compile to an object or assembly file:
  - `clang --target=aarch64-linux-android -O2 -c input.c -o input.o`
  - `clang --target=aarch64-linux-android -O2 -S input.c -o input.s`
- Inspect the result with `llvm-objdump -d` and load the object into Ghidra for ABI or structure-offset comparison.
- On Windows without a host MSVC/SDK, producing a linked `.exe` is not required; use `-c` to emit an object file and validate it in isolation.
- Prefer `llvm-objdump` for disassembly and section inspection before loading artifacts into Ghidra.

## 7. LIEF path handling on Windows

On Windows, `lief.parse(str_path)` returns `None` for non-ASCII paths. Always pass a binary file object (`open(path, "rb")`) or `bytes` (`list(Path(path).read_bytes())`) instead.

## 8. Remote binary analysis (hybrid mode)

- Never pass a remote path to local `rea` (Ghidra) or local `llvm-*`/`objdump` tools. They cannot open an SSH or ADB path and will hang or fail.
- Pull the artifact into the local quarantine directory first: `scp <host>:<remote-module.ko> .kilo-cache/remote/` for Linux SSH targets, or `adb pull <remote-lib.so> .kilo-cache/remote/` for Android boards using a system `adb`.
- Analyze only the pulled copy under `.kilo-cache/remote/`, and re-pull after every rebuild so the local copy never goes stale.
- Keep remote-side actions (build, `insmod`, `dmesg`, `logcat`) on the remote host; local `rea`, `clang`, and `llvm-*` tools work exclusively on files already pulled into `.kilo-cache/remote/`.

## Core Dump Analysis (Batch LLDB)

- Always run `lldb` in batch mode (`lldb -b -o "..."`); never launch interactive debugger sessions.
- When a full `rootfs` is unavailable:
  1. Run `llvm-readelf -n <core>` to inspect `NT_FILE` load addresses and map any locally available `.so` via `target modules add <so>` + `target modules load --file <so> --slide <base_addr>`.
  2. If `thread backtrace` unwinds into `???` due to missing `.so` symbols, inspect `register read lr` (`image lookup -a <lr>`) and scan the raw stack via `memory read -f A -c 64 $sp` to recover caller frames in the main executable.

## Cross-Compilation & Binary Pattern Scanning

- Prefer `zig cc -target <triple>` when compiling standalone ARM32/ARM64 Linux test binaries or `LD_PRELOAD` hooks without a host sysroot, for example `zig cc -target aarch64-linux-gnu -O2 -o test test.c` or `zig cc -target arm-linux-gnueabihf -O2 -shared -fPIC -o hook.so hook.c`. Inspect the result with `llvm-readelf` and `llvm-objdump`.
- Use `cmake -G Ninja` + `ninja` for reproducible builds when a project already provides CMake metadata.
- Use `yara-python` for scanning binary byte patterns or crypto constants that text-based `rg` cannot match: `python -c "import yara; r=yara.compile(source='rule m { strings: $a = { DE AD BE EF } condition: $a }'); print(r.match('<binary>'))"`. Keep rules in the project and scan only artifacts already pulled into `.kilo-cache/remote/`.

## Binary Header and Protocol Parsing

- Use `construct` for declarative binary headers, firmware metadata, and protocol frames instead of hand-maintained `struct.unpack` offsets. Define each field once and reuse the parser for validation and extraction.
