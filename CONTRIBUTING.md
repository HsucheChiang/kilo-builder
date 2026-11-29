# Contributing to kilo-builder

This guide is for maintainers who build, extend, and validate `kilo-kit`. The public overview is in `README.md`.

## 1. Repository layout

```
kilo-builder/
|-- pixi.toml                     Workspace, features, environments, target platforms
|-- pixi.lock                     Resolved lockfile for linux-64, osx-arm64, win-64
|-- build.ps1                     Windows packager and zip builder
|-- build.sh                      Linux/macOS packager and zip builder
|-- README.md                     Public project overview and quick start
|-- CONTRIBUTING.md               This maintainer guide
|-- LICENSE                       MIT License for the kilo-builder project
|-- kilo-kit/                     Source tree installed as the offline bundle
|   |-- bin/
|   |   |-- linux-64/             opencode, codebase-memory-mcp
|   |   |-- osx-arm64/            opencode, codebase-memory-mcp
|   |   `-- win-64/               opencode.exe, codebase-memory-mcp.exe
|   |-- launcher/
|   |   |-- Start-Kilo.vbs        Windows GUI launcher
|   |   |-- kilo.cmd              Thin wrapper for _internal/kilo-cli.ps1
|   |   |-- gui-launcher.ps1      Windows GUI logic
|   |   |-- kilo-cli.ps1          Windows CLI dispatcher: run/vscode/apply/apply-hybrid/core/full/doctor/clean
|   |   |-- kilo                  Unix TUI and dispatcher: run/vscode/apply/hybrid/core/full/doctor/clean
|   |   |-- Start-Kilo.command    macOS double-click launcher
|   |   `-- README.txt            End-user quick start packaged at the zip root
|   |-- licenses/                 Third-party notices and pixi.lock snapshot
|   |-- opt/
|   |   |-- ghidra/               Ghidra distribution for the full profile
|   |   `-- rea-<platform>/       Node install tree for rea-agents
|   |-- packs/                    Six self-extracting pixi-pack archives
|   |-- rules/
|   |   |-- embedded-core.md      Core agent rules
|   |   `-- re-tools.md           Full-profile reverse-engineering rules
|   |-- init.ps1                  Windows environment extractor
|   |-- init.sh                   Unix environment extractor
|   |-- kilo-tpl.ps1              Windows project-template generator
|   |-- kilo-tpl                  Unix project-template generator
|   |-- oc.ps1                    Windows upstream OpenCode launcher
|   |-- oc                        Unix upstream OpenCode launcher
|   `-- THIRD_PARTY_NOTICES.md
`-- dist/
    |-- kilo-kit-vendor-assets.zip
    |-- kilo-kit-linux-64.zip
    |-- kilo-kit-osx-arm64.zip
    `-- kilo-kit-win-64.zip
```

## 2. Build pipeline

1. `pixi.toml` defines the dependency features, the `core` and `full` environments, and the three target platforms.
2. `pixi lock` resolves `pixi.lock` for `linux-64`, `osx-arm64`, and `win-64`.
3. `pixi-pack` creates six self-extracting archives in `kilo-kit/packs/`:
   - `core` and `full` for each platform.
   - Windows output uses `.ps1` and the `__END_HEADER__` / `__END_ARCHIVE__` markers.
   - Unix output uses `.sh` and the `@@END_HEADER@@` / `@@END_ARCHIVE@@` markers.
4. Copy `pixi.lock` to `kilo-kit/licenses/pixi.lock`.
5. `build.ps1` (Windows) or `build.sh` (Linux/macOS) stages `kilo-kit` into `dist/stage-<platform>/kilo-kit/` and creates the three release zips.

The `kilo-kit/bin` and `kilo-kit/opt` source trees are distributed as `kilo-kit-vendor-assets.zip` on the GitHub Releases page and are intentionally excluded from Git. Extract the archive to the repository root before building and verify:

```text
SHA256: 27d42ed8797175c973a1d8d8a1468e217c62fd2115161d2a7c831efd2f98c880
```

The build scripts stop with a clear error if either directory is missing.

Both build scripts copy the same logical payload:

- Top-level launchers: `Start-Kilo.vbs` + `kilo.cmd` on Windows, `Start-Kilo.command` + `kilo` on macOS, `kilo` on Linux.
- `_internal/` scripts, `licenses/`, `rules/`, `bin/<platform>/`, and the matching platform packs.
- `opt/ghidra` and `opt/rea` (created from `opt/rea-<platform>` with `.bin` directories stripped).
- `remote-bin/codebase-memory-mcp` for non-Linux bundles.

Both scripts preserve POSIX mode metadata:

- `build.ps1` uses Python `zipfile` with `create_system = 3` and `external_attr`, and requires Python 3 on the build host.
- `build.sh` uses `zip -rq` and chmods staged Unix launchers, `bin/<platform>/*`, `remote-bin/*`, and Ghidra support launchers before zipping.
- Both use forward-slash entry names only.

## 3. Upgrading packages and runtimes

### Lockfile updates

Use `pixi update <package>` for a targeted update or `pixi lock` after changing constraints. Verify all three platform sections in `pixi.lock` before packing.

### OpenJDK and Ghidra

- Windows: conda-forge JDK 25+ installs `java.exe` under `env\Library\bin`. `kilo-tpl.ps1` and `oc.ps1` must resolve `JAVA_HOME` to `env\Library`, then `env\Library\lib\jvm`, then `env`.
- Unix: conda-forge JDK installs under `env/lib/jvm`. `kilo-tpl` and `oc` must resolve `JAVA_HOME` to `env/lib/jvm`, then `env`.
- `GHIDRA_INSTALL_DIR` must point to `_internal/opt/ghidra`.
- After changing JDK or Ghidra, run `kilo-tpl apply` in a temporary project and inspect `mcp.rea.environment.JAVA_HOME` and the generated `kilo.code-workspace`.
- In pack listings, verify the generic path `channel/<platform>/openjdk-25.*`; do not hard-code a single build hash.

### Bundled clang

- `clang` is a `full` feature dependency and is bundled under `_internal/env/bin/clang` (Linux/macOS) or `_internal\env\Library\bin\clang.exe` (Windows).
- `kilo doctor` reports the bundled path when the active profile is `full`.
- Use it for `-fsyntax-only`, `-E`, and native or cross-target `-c`/`-S` output. Inspect `.o`/`.s` files with `llvm-objdump` and Ghidra for ABI and structure-offset validation.
- On Windows without a host MSVC/SDK, linking a full `.exe` is optional; `-c` is sufficient for isolated checks.

### markitdown

- `markitdown` is declared in `[pypi-dependencies]` with the `docx`, `pdf`, `pptx`, and `xlsx` extras.
- Verify the offline conversion path for `.docx`, `.pdf`, `.pptx`, and `.xlsx` after changing the version or extras.
- The extras add `mammoth`, `pdfminer-six`, `pdfplumber`, and `pypdfium2` to the lockfile.

### cppcheck on Windows

- `cppcheck.exe` resolves `cfg` and `platforms` relative to `env\Library\bin`, while the conda package stores them under `env\share\Cppcheck`.
- `init.ps1` copies `cfg` and `platforms` from `share\Cppcheck` to `Library\bin` when the target does not exist.
- The copies are physical directories, not junctions or symlinks, and are idempotent across repeated runs and `core`/`full` switches.

### rea-agents

- Keep `nodejs = "22.*"` unless the new REA release requires a different Node major.
- Launch with the `"mcp"` subcommand. Without it, `rea.mjs` prints CLI help and exits.
- Keep `"timeout": 30000` for cold start; the MCP catalog is large.
- Keep `"enabled": false` by default in `.kilo/kilo.jsonc`.
- Update `kilo-kit/rules/re-tools.md` whenever the exposed tool names change.
- REA 6.10.1 has a 5,000 ms internal Java probe. A first cold-start `binary_session` can return `runtime_unavailable`; retry once. Warm runs complete in under a second.

### cbm

- `codebase-memory-mcp 0.12.1` honors `CBM_CACHE_DIR` and `CBM_RUNTIME_DIR`.
- `kilo-tpl` and `kilo-tpl.ps1` must pre-create:
  - `.kilo-cache/cbm`
  - `.kilo-cache/cbm-rt`
  - `.kilo-cache/cfg`
- Set only the `cbm` server environment in both `.kilo/kilo.jsonc` and `.kilo-cache/opencode.json`:
  - `CBM_CACHE_DIR = <project>/.kilo-cache/cbm`
  - `CBM_RUNTIME_DIR = <project>/.kilo-cache/cbm-rt`
  - `XDG_CONFIG_HOME = <project>/.kilo-cache/cfg`
- `CBM_RUNTIME_DIR` must exist before startup; otherwise the daemon fails with `secure daemon endpoint could not be created`.
- `oc` and `oc.ps1` recreate `cbm-rt` before launch if the file was removed.
- Keep all databases, locks, and logs under `.kilo-cache/`. A correct build produces zero-byte changes in the host home cache.

### Single config source

- Every MCP change belongs in both `kilo-kit/kilo-tpl.ps1` and `kilo-kit/kilo-tpl`.
- Every MCP entry must be written to both `.kilo/kilo.jsonc` and `.kilo-cache/opencode.json`.
- Do not generate legacy config trees or a project-root `opencode.json`.

## 4. Adding new tools or MCP servers

### Conda-forge CLI tools

1. Add the dependency to the correct `pixi.toml` table:
   - Core, all platforms: `[dependencies]`
   - Core, Linux only: `[target.linux-64.dependencies]`
   - Full, all platforms: `[feature.re.dependencies]`
   - Full, platform-specific: `[feature.re.target.<platform>.dependencies]`
2. Run `pixi lock` or `pixi update <package>`.
3. Update the isolated PATH guidance in both `kilo-tpl` and `kilo-tpl.ps1` if the binary does not land in the existing `env` paths.
4. Add a `doctor` check for full-profile-only tools, similar to the bundled `clang` check.
5. Update the relevant rule file if agents should prefer the new tool.

### Standalone prebuilt binaries

1. Place the executable under `kilo-kit/bin/<platform>/`.
2. Set executable permissions on Unix source files.
3. `build.ps1` writes POSIX modes for all zips; `build.sh` chmods staged `bin/<platform>/*` before zipping.
4. Add the license to `kilo-kit/licenses/` and update `THIRD_PARTY_NOTICES.md`.
5. If the binary needs shared libraries, place them beside the executable and update the launcher paths or the generated `isolated-env.md`.
6. On macOS, clear the quarantine flag after copying new binaries. See the macOS quick start in `README.md`.

### Node, Python, and MCP servers

1. Place Node install trees under `kilo-kit/opt/<component>-<platform>/`.
2. Extend both `build.ps1` and `build.sh` so `opt/<component>-<platform>` is copied to `_internal/opt/<component>` and `.bin` directories are stripped.
3. Install native and cross-platform trees with `npm install --prefix ... --os=<os> --cpu=<cpu>`. Native packages should be built on the target OS when possible.
4. Declare Python packages in `[pypi-dependencies]` or `[feature.re.pypi-dependencies]` so `pixi-pack` bundles wheels. Prefer wheels over source distributions.
5. Register the server in both project-template generators and both runtime config targets.
6. Default new servers to `"enabled": false` unless they are lightweight and required for every task. Use `"timeout": 30000` for heavy cold starts.
7. For STDIO servers, start the exact command manually and verify that it stays alive and speaks JSON-RPC on stdin/stdout.
8. Update `kilo-kit/rules/re-tools.md` or a new rule file with stable tool names.

### Build script alignment

When adding a new payload component, update both `build.ps1` and `build.sh`:

- Copy the component into `_internal/`.
- Apply the same executable-bit rules.
- Keep pack selection and license copying identical.
- Re-run both builds and compare zip entry sets before release.

## 5. Pre-release verification checklist

### Syntax and encoding

- Run `PSParser::Tokenize` over every `.ps1` file.
- Run `bash -n` over `build.sh`, `init.sh`, `kilo-tpl`, `oc`, and the top-level `kilo`.
- Confirm UTF-8 without BOM for scripts, rules, and public documentation.
- Confirm public documentation is ASCII-only English.
- Confirm Unix scripts use LF line endings.

### Pack verification

- List the six packs in `kilo-kit/packs/`.
- Decode the `full` packs and confirm `channel/<platform>/openjdk-25.*` is present and `openjdk-21` is absent.
- Confirm bundled `clang` is present in the full environment.
- Confirm the `markitdown` extras are present in the lockfile.

### Zip structure and permissions

- Confirm every zip entry uses `/`, never `\`.
- For Linux and macOS zips, confirm `kilo`, `Start-Kilo.command`, `init.sh`, `kilo-tpl`, `oc`, `bin/<platform>/*`, `remote-bin/*`, and `opt/ghidra/support/analyzeHeadless` have POSIX `+x`.
- Confirm all Unix scripts are LF-only and BOM-free.
- Compare entry sets between `build.ps1` and `build.sh` output; they must match.

### Runtime smoke test

- Extract the zip to a temporary directory outside the repository.
- Run `init`/`full`, then `kilo-tpl apply`.
- Confirm `.kilo/kilo.jsonc`, `.kilo-cache/opencode.json`, and `.kilo/rules/isolated-env.md` exist.
- Confirm `cbm` indexes under `.kilo-cache/cbm` and `.kilo-cache/cbm-rt` with no host-cache changes.
- Enable `rea`, call `binary_session`, `open_binary`, `binary_overview`, `analyze_function`, `xrefs`, and `close_binary`, then disable it.
- Run `oc mcp list` / `oc.ps1 mcp list`.
- Run `clean` and remove the temporary directory.

### Documentation and release data

- Update the release artifact size table in `README.md` with the latest bytes and timestamps.
- If `kilo-kit/launcher/README.txt` changes, rebuild only the zips with `build.ps1`; do not re-run `pixi-pack`.
- Keep build and pack logs in temporary files; do not commit full logs.

## 6. Release checklist

1. Update `pixi.toml` and run `pixi lock`.
2. Rebuild the six packs with `pixi-pack`.
3. Copy `pixi.lock` to `kilo-kit/licenses/pixi.lock`.
4. Update `kilo-kit/launcher/README.txt` if the quick start changed.
5. Run `build.ps1` or `build.sh`.
6. Run the syntax, encoding, pack, zip, and runtime checks above.
7. Refresh the artifact sizes in `README.md`.
8. Publish the four dist/*.zip files (the three platform bundles plus kilo-kit-vendor-assets.zip).
