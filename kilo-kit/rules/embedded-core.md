# Embedded C/C++ Cross-Compilation, Document Reading & Debugging Rules

## 1. Code Navigation & Static Analysis
-Always use `rg` for text search and `fd` for file discovery.
-Use `jq` on POSIX and `gojq` on Windows for JSON queries; use `ast-grep` (`sg`) for syntax-aware structural search and rewrites.
-Prefer the `cbm` (codebase-memory-mcp) tools to trace cross-module call graphs and symbol references instead of reading large source files in full.
-This is a cross-compilation environment. **Never** include host system headers (`/usr/include`).
-After modifying C/C++ files, run `cppcheck --enable=warning,portability <file>` on changed files to catch pointer, bounds, or memory issues, then verify with the project's single-module build command.

### Compilation Database & Syntax Check Fallback

-Prefer `compile_commands.json` for `clangd`, `clang -fsyntax-only`, and static analysis. Pass `-p <dir>` when it is not in the current directory.
-If it is missing, silently try the project helper `scripts/clang-tools/gen_compile_commands.py`, then `compiledb make -n` (or pipe the project's `make -n` output into `compiledb`).
-If the host has no complete build environment, parse `-I` and `-D` flags from `Makefile`, `Kbuild`, or `Android.bp` and write them to `compile_flags.txt` in the source root (or the affected module directory).
-For kernel drivers, add `-D__KERNEL__` and the matching `--target=<triple>` automatically.
-Never block on a missing compilation database and never ask the user for compiler parameters; degrade to `compile_flags.txt` and continue.

## 2. Build Artifacts & Crash Triage (Semi-Automated Workflow)
-Keep unstripped binaries (built with `-g` debug symbols) on the build server for GDB/addr2line symbolication, and stage stripped deployment artifacts in a dedicated output folder for manual flashing onto the target board.
-When analyzing core dumps or backtraces placed in `./crash_tmp/`:
  -Prefer the project toolchain's `${CROSS_COMPILE}gdb -batch -ex "set sysroot <sysroot>" -ex "bt full" -ex "thread apply all bt" <unstripped_bin> <core_file>` for non-interactive analysis.
  -For raw address backtraces, use `${CROSS_COMPILE}addr2line -e <unstripped_bin> -f -p <addr>` to resolve exact file names and line numbers.
-Never run interactive commands that block the terminal indefinitely.
- If ${CROSS_COMPILE} is unavailable on the host and ull profile is active, use llvm-addr2line -e <unstripped_bin> -f -p <addr> and llvm-objdump -d as cross-architecture fallbacks.
- For automated UART serial log capture without host serial clients, write a short Python script using pyserial (serial.Serial).

## 3. Local Document Inspection & Reporting
-**Never** open `.pdf`, `.xlsx`, `.docx`, or `.pptx` files directly with `read_file`.
-Before extracting a PDF, run `pdfinfo <file>` to check the page count. If it exceeds 20 pages, do not dump the entire document; locate relevant pages with `pdftotext` + `rg`, then extract only the target range via `pdftotext -layout -f <start> -l <end> <file> -`.
-For large Excel workbooks (Pinmux, BOM, test matrices), run a short Python script using `pandas` or `openpyxl` to inspect sheet names and headers first, then filter rows programmatically.
-For Word, PowerPoint, or short PDFs, convert via `markitdown <file> > /tmp/doc.md` and read in sections.
-Write analysis reports in clean Markdown first (e.g., `report.md`). Convert to Word when requested via `pandoc report.md -o report.docx`.
