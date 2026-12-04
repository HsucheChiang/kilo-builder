# Embedded C/C++ Cross-Compilation, Document Reading, and Debugging Rules

## 1. Code navigation and static analysis

- Use `rg` for text search and `fd` for file discovery.
- Use `ast-grep` (`sg`) for syntax-aware structural search and safe rewrites.
- Query JSON with `jq` on Linux/macOS and `gojq` on Windows.
- Prefer the `cbm` (codebase-memory-mcp) tools to trace cross-module call graphs and symbol references instead of reading large source files in full.
- This is a cross-compilation environment. Never include host system headers from `/usr/include`.
- After changing C or C++ files, run `cppcheck --enable=warning,portability <file>` on each changed file to catch pointer, bounds, and memory issues. Then verify with the project's single-module build command.
- In the full profile, when `compile_commands.json` is available, run `clang-tidy -p <build_dir> <file>` for deeper memory, lifetime, and undefined-behavior checks alongside `cppcheck`. Prefer the project's `.clang-tidy` configuration when present, and use `clang-format` for consistent C/C++ formatting.

### Compilation database and syntax-check fallback

- Prefer `compile_commands.json` for `clangd`, `clang -fsyntax-only`, and static analysis. Pass `-p <dir>` when the database is not in the current directory.
- If the database is missing, try the project helper `scripts/clang-tools/gen_compile_commands.py`, then `compiledb make -n` (or pipe the project's `make -n` output into `compiledb`).
- If the host has no complete build environment, parse the `-I` and `-D` flags from `Makefile`, `Kbuild`, or `Android.bp` and write them to `compile_flags.txt` in the source root or affected module directory.
- For kernel drivers, add `-D__KERNEL__` and the matching `--target=<triple>` automatically.
- Never block on a missing compilation database and never ask the user for compiler parameters. Degrade to `compile_flags.txt` and continue.

## 2. Build artifacts and crash triage

Keep unstripped binaries (built with `-g`) on the build server for GDB and addr2line symbolication, and stage stripped deployment artifacts in a dedicated output folder for manual flashing onto the target board.

When analyzing core dumps or backtraces placed in `./crash_tmp/`:

- Prefer the project toolchain's `${CROSS_COMPILE}gdb -batch -ex "set sysroot <sysroot>" -ex "bt full" -ex "thread apply all bt" <unstripped_bin> <core_file>` for non-interactive analysis.
- For raw address backtraces, use `${CROSS_COMPILE}addr2line -e <unstripped_bin> -f -p <addr>` to resolve exact file names and line numbers.
- Never run interactive commands that block the terminal indefinitely.
- If `${CROSS_COMPILE}` is unavailable on the host and the full profile is active, use `llvm-addr2line -e <unstripped_bin> -f -p <addr>` and `llvm-objdump -d` as cross-architecture fallbacks.
- For automated UART serial log capture and boot-time measurement without host serial clients, write a short non-interactive Python script using `pyserial` (`serial.Serial`); never open an interactive serial terminal.

## 3. Local document inspection and reporting

- Never open `.pdf`, `.xlsx`, `.docx`, or `.pptx` files directly with the file reader.
- Before extracting a PDF, run `pdfinfo <file>` to check the page count. If it exceeds 20 pages, locate the relevant pages with `pdftotext` and `rg`, then extract only the target range with `pdftotext -layout -f <start> -l <end> <file> -`.
- For large Excel workbooks (pinmux tables, BOMs, test matrices), use a short Python script with `pandas` or `openpyxl` to inspect sheet names and headers first, then filter rows programmatically.
- For Word, PowerPoint, or short PDFs, convert with `markitdown <file> > /tmp/doc.md` and read the result in sections.
- Write analysis reports in clean Markdown first, such as `report.md`. Convert to Word when requested with `pandoc report.md -o report.docx`.
