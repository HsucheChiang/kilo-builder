# Contributing to kilo-builder

This guide is for maintainers who build, extend, and validate `kilo-kit`. The public overview is in `README.md`.

## 1. Repository layout

```
kilo-builder/
|-- pixi.toml                     Workspace, features, environments, target platforms
|-- pixi.lock                     Resolved lockfile for linux-64, osx-arm64, win-64
|-- build.ps1                     Windows packager and zip builder
|-- build.sh                      Linux/macOS packager and zip builder
|-- scripts/verify_licenses.py    Pack license and forbidden-MKL gate used by both builders
|-- scripts/write_sha256sums.py   Generates dist/SHA256SUMS.txt after packaging
|-- README.md                     Public project overview and quick start
|-- CONTRIBUTING.md               This maintainer guide
|-- LICENSE                       MIT License for the kilo-builder project
|-- .cbmignore                    Excludes opt/ from codebase-memory-mcp indexing
|-- kilo-kit/                     Source tree installed as the offline bundle
|   |-- bin/
|   |   |-- linux-64/             opencode, codebase-memory-mcp
|   |   |-- osx-arm64/            opencode, codebase-memory-mcp
|   |   `-- win-64/               opencode.exe, codebase-memory-mcp.exe
|   |-- launcher/
|   |   |-- Start-Kilo.vbs        Windows GUI launcher
|   |   |-- kilo.cmd              Thin wrapper for _internal/kilo-cli.ps1
|   |   |-- gui-launcher.ps1      Windows GUI logic
|   |   |-- kilo-cli.ps1          Windows CLI dispatcher: run/vscode/hybrid/core/full/doctor/clean
|   |   |-- kilo                  Unix TUI and dispatcher: run/vscode/hybrid/core/full/doctor/clean
|   |   |-- Start-Kilo.command    macOS double-click launcher
|   |   `-- README.txt            End-user quick start packaged at the zip root
|   |-- licenses/                 Third-party license texts, pixi.lock, and PyPI manifest
|   |-- SOURCE_OFFER.md           GPL/LGPL/MPL/APSL source written offer
|   |-- opt/
|   |   |-- ghidra/               Ghidra distribution for the full profile
|   |   |-- jadx/                 jadx 1.5.7 without JRE, plus LICENSE and NOTICE
|   |   `-- rea-<platform>/       Node install tree for rea-agents
|   |-- packs/                    Six self-extracting pixi-pack archives
|   |-- rules/
|   |   |-- embedded-core.md      Core agent rules
|   |   `-- re-tools.md           Full-profile reverse-engineering rules
|   |-- scripts/
|   |   |-- tpl_core.py           Unified cross-platform engine: sync / hybrid / clean
|   |   |-- launch_env.sh         POSIX personal-space, XDG, .env, and sync bootstrap
|   |   `-- launch-env.ps1        Windows personal-space, XDG, .env, and sync bootstrap
|   |-- templates/
|   |   |-- user.env.example      Example personal .env (any KEY=VALUE, no allow-list)
|   |   `-- user-config.example.json  Example personal config.json
|   |-- init.ps1                  Windows environment extractor
|   |-- init.sh                   Unix environment extractor
|   |-- kilo-tpl.ps1              Thin Windows forwarder to scripts/tpl_core.py
|   |-- kilo-tpl                  Thin Unix forwarder to scripts/tpl_core.py
|   |-- oc.ps1                    Windows upstream OpenCode launcher
|   |-- oc                        Unix upstream OpenCode launcher
|   `-- THIRD_PARTY_NOTICES.md
`-- dist/
    |-- kilo-kit-vendor-assets.zip
    |-- kilo-kit-linux-64.zip
    |-- kilo-kit-osx-arm64.zip
    |-- kilo-kit-win-64.zip
    |-- kilo-kit-win-64.zip.001
    |-- kilo-kit-win-64.zip.002
    `-- SHA256SUMS.txt
```

## 2. Build pipeline

1. `pixi.toml` defines the dependency features, the `core` and `full` environments, and the three target platforms.
2. `pixi lock` resolves `pixi.lock` for `linux-64`, `osx-arm64`, and `win-64`.
3. `pixi-pack` creates six self-extracting archives in `kilo-kit/packs/`:
   - `core` and `full` for each platform.
   - Windows output uses `.ps1` and the `__END_HEADER__` / `__END_ARCHIVE__` markers.
   - Unix output uses `.sh` and the `@@END_HEADER@@` / `@@END_ARCHIVE@@` markers.
4. Copy `pixi.lock` to `kilo-kit/licenses/pixi.lock`.
5. `scripts/verify_licenses.py` checks the packs for forbidden MKL archives and requires a license record for every `.conda` and `.whl`.
6. `build.ps1` (Windows) or `build.sh` (Linux/macOS) stages `kilo-kit` into `dist/stage-<platform>/kilo-kit/`, creates the three release zips, and regenerates `dist/SHA256SUMS.txt`.

The `kilo-kit/bin` and `kilo-kit/opt` source trees are distributed as `kilo-kit-vendor-assets.zip` on the GitHub Releases page and are intentionally excluded from Git. The archive also restores `kilo-kit/licenses`, `kilo-kit/THIRD_PARTY_NOTICES.md`, and `kilo-kit/SOURCE_OFFER.md`. Extract it to the repository root before building and verify it against the `SHA256SUMS.txt` file attached to the GitHub Release.

The build scripts stop with a clear error if either directory is missing.

Both build scripts copy the same logical payload:

- Top-level launchers: `Start-Kilo.vbs` + `kilo.cmd` on Windows, `Start-Kilo.command` + `kilo` on macOS, `kilo` on Linux.
- Top-level `.cbmignore`, which keeps `opt/` out of codebase-memory-mcp indexing in the extracted kit.
- `_internal/` scripts (including `scripts/`), `licenses/`, `rules/`, `bin/<platform>/`, `THIRD_PARTY_NOTICES.md`, `SOURCE_OFFER.md`, and the matching platform packs.
- `templates/` at the zip root, so users can copy `templates/user.env.example` and `templates/user-config.example.json` into `user/`.
- `opt/ghidra`, `opt/jadx`, and `opt/rea` (created from `opt/rea-<platform>` with `.bin` directories stripped).
- `remote-bin/codebase-memory-mcp` for non-Linux bundles.

Both scripts must **never** stage or package the personal space `kilo-kit/user/`:

- `build.ps1` removes staged `user/` directories and its zip walk skips any directory named `user`.
- `build.sh` removes staged `user/` directories and passes `-x 'kilo-kit/user/*' -x 'kilo-kit/_internal/user/*'` to `zip`.
- The same rule applies when refreshing `kilo-kit-vendor-assets.zip`: it is built from `kilo-kit/bin`, `kilo-kit/opt`, `kilo-kit/licenses`, `kilo-kit/THIRD_PARTY_NOTICES.md`, and `kilo-kit/SOURCE_OFFER.md` only and must never include `kilo-kit/user/`. `kilo-kit/packs` ships inside the platform bundles.

Any change to which files are staged must be applied to both build scripts.

Both scripts preserve POSIX mode metadata:

- `build.ps1` uses Python `zipfile` with `create_system = 3` and `external_attr`, and requires Python 3 on the build host.
- `build.sh` uses `zip -rq` and chmods staged Unix launchers, `bin/<platform>/*`, `remote-bin/*`, `opt/jadx/bin/jadx*`, and Ghidra support launchers before zipping.
- Both use forward-slash entry names only.

## 3. Upgrading packages and runtimes

### Lockfile updates

Use `pixi update <package>` for a targeted update or `pixi lock` after changing constraints. Verify all three platform sections in `pixi.lock` before packing.

### OpenJDK and Ghidra

- Windows: conda-forge JDK 25+ installs `java.exe` under `env\Library\bin`. `tpl_core.py` (`java_home`), `kilo-tpl.ps1`, and `oc.ps1` must resolve `JAVA_HOME` to `env\Library`, then `env\Library\lib\jvm`, then `env`.
- Unix: conda-forge JDK installs under `env/lib/jvm`. `tpl_core.py` (`java_home`), `kilo-tpl`, and `oc` must resolve `JAVA_HOME` to `env/lib/jvm`, then `env`.
- `GHIDRA_INSTALL_DIR` must point to `_internal/opt/ghidra`.
- After changing JDK or Ghidra, run `kilo-tpl sync` in a temporary project and inspect `mcp.rea.environment.JAVA_HOME` and the generated `kilo.code-workspace`.
- In pack listings, verify the generic path `channel/<platform>/openjdk-25.*`; do not hard-code a single build hash.

### Bundled clang

- `clang` is a `full` feature dependency and is bundled under `_internal/env/bin/clang` (Linux/macOS) or `_internal\env\Library\bin\clang.exe` (Windows).
- `kilo doctor` reports the bundled path when the active profile is `full`.
- Use it for `-fsyntax-only`, `-E`, and native or cross-target `-c`/`-S` output. Inspect `.o`/`.s` files with `llvm-objdump` and Ghidra for ABI and structure-offset validation.
- On Windows without a host MSVC/SDK, linking a full `.exe` is optional; `-c` is sufficient for isolated checks.

### jadx

- `kilo-kit/opt/jadx/` holds the unmodified jadx 1.5.7 no-JRE distribution from `jadx-1.5.7.zip`.
- Keep `opt/jadx/LICENSE` and `opt/jadx/NOTICE` byte-identical to upstream; `licenses/jadx-LICENSE.txt` and `licenses/jadx-NOTICE.txt` are the centralized copies.
- `build.ps1` and `build.sh` copy `opt/jadx` into `_internal/opt/jadx`; both set `+x` on `bin/jadx` and `bin/jadx-gui`.
- `launch_env.sh`, `launch-env.ps1`, `oc`, and `oc.ps1` prepend `opt/jadx/bin` to `PATH` and default `JADX_OPTS=-Xmx4g`.
- jadx shares the `full` profile JDK; do not bundle a JRE.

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
- Keep `"timeout": 300000` for cold start; the MCP catalog is large.
- Keep `REA_GHIDRA_STARTUP_TIMEOUT_MS=120000` in the `rea` environment for the first Ghidra startup.
- Keep `"enabled": false` by default in `.kilo/kilo.jsonc`.
- Update `kilo-kit/rules/re-tools.md` whenever the exposed tool names change.
- REA 6.10.1 has a 5,000 ms internal Java probe. A first cold-start `rea_binary_session` can return `runtime_unavailable`; retry once. Warm runs complete in under a second.

### cbm

- `codebase-memory-mcp 0.12.1` honors `CBM_CACHE_DIR` (index/config store) and `CBM_RUNTIME_DIR` (daemon socket coordination only).
- `kilo-kit/scripts/tpl_core.py` pre-creates `.kilo-cache/cbm`, `.kilo-cache/cfg`, and the runtime directory.
- Set only the `cbm` server environment in both `.kilo/kilo.jsonc` and `.kilo-cache/opencode.json`:
  - `CBM_CACHE_DIR = <project>/.kilo-cache/cbm`
  - `CBM_RUNTIME_DIR = <runtime dir from cbm_runtime_dir()>`
  - `XDG_CONFIG_HOME = <project>/.kilo-cache/cfg`
- POSIX `AF_UNIX` `sun_path` is 104 bytes on macOS (103 usable) and 108 on Linux. The runtime directory is therefore decoupled from the project path and derived from `sha256(realpath(project))[:8]`:
  - Linux: `$XDG_RUNTIME_DIR/kc/<hash8>` when set, writable, and short enough; otherwise `/tmp/kc-<uid>/<hash8>`.
  - macOS: `/tmp/kc-<uid>/<hash8>` (never `$TMPDIR`, which is too long).
  - Windows: `<project>/.kilo-cache/cbm-rt` (unchanged).
  - Parents are created `0700`, must not be symlinks, and must be owned by the current uid. `tpl_core.py` rejects candidates that leave fewer than 64 bytes for `cbm-daemon-<uid>/cbm-<16hex>.sock`.
- `CBM_RUNTIME_DIR` must exist before startup; otherwise the daemon fails with `secure daemon endpoint could not be created`.
- `oc` asks `tpl_core.py runtime-dir` to recreate the directory before launch; do not hardcode a runtime path in the launchers.
- Keep all databases, locks, and logs under `.kilo-cache/`. A correct build produces zero-byte changes in the host home cache.

### Single config source

- All template generation lives in `kilo-kit/scripts/tpl_core.py`. Do not add generation logic to `kilo-tpl` or `kilo-tpl.ps1`; they are thin forwarders and must behave identically.
- `sync` computes both `.kilo/kilo.jsonc` and `.kilo-cache/opencode.json` from one merged dictionary and writes a file only when its bytes change.
- User overlays come from `<user_dir>/config.json`, parsed with the standard `json.loads()`. Do not add a hand-written JSONC parser. A syntax error must print the file, line, and column, and abort without writing.
- `mcp` and `provider` deep-merge nested objects; lists and scalars replace the builtin value. Never concatenate `command`/`args` arrays.
- After merging, drop any `mcp` entry that is missing `type`, a `local` entry without `command`, or a `remote` entry without `url`; print a warning instead of writing a broken config.
- `.kilo/kilo.jsonc` defaults to `"$schema": "https://app.kilo.ai/config.json"` (user config may override it); `.kilo-cache/opencode.json` always keeps `"https://opencode.ai/config.json"`.
- `instructions` for OpenCode are ordered builtin rules, then `config.json` rules (relative paths resolved against the kit root), then the project `.kilo-hybrid.md`. `.kilo/kilo.jsonc` contains only the user/hybrid entries and omits the field when empty, because Kilo Code loads `.kilo/rules` automatically.
- `prepare_cache_dir` keeps `.kilo-cache` inside the project on ext4/APFS, but on `nfs`/`nfs4`/`9p` links it to `/tmp/$USER/kilo-cache-<hash>` and recreates the target on every sync.
- Launch environment (personal space, XDG isolation, `.env`, pre-launch sync) lives in `scripts/launch_env.sh` and `scripts/launch-env.ps1`. Keep both behaviorally identical; `user/.env` must never override an inherited host variable.
- When testing personal-space overrides, point `KILO_USER_DIR` at a temporary directory and delete it afterwards; never commit a `user/` folder.
- Do not generate legacy config trees or a project-root `opencode.json`.

## 4. Adding new tools or MCP servers

### Conda-forge CLI tools

1. Add the dependency to the correct `pixi.toml` table:
   - Core, all platforms: `[dependencies]`
   - Core, Linux only: `[target.linux-64.dependencies]`
   - Core, POSIX only: `[target.linux-64.dependencies]` and `[target.osx-arm64.dependencies]`
   - Core, Windows only: `[target.win-64.dependencies]`
   - Full, all platforms: `[feature.re.dependencies]`
   - Full, platform-specific: `[feature.re.target.<platform>.dependencies]`
2. Run `pixi lock` or `pixi update <package>`.
3. Update the isolated PATH guidance in `kilo-kit/scripts/tpl_core.py` (the `workspace_doc` and `isolated_env_md` helpers) if the binary does not land in the existing `env` paths.
4. Add a `doctor` check for full-profile-only tools, similar to the bundled `clang` check.
5. Update the relevant rule file if agents should prefer the new tool.

`jq` is not published for `win-64` on conda-forge, so Windows uses the jq-compatible `gojq` package while Linux/macOS use `jq`. `android-tools`/`adb` is not published on conda-forge for any of the three platforms, so the kit does not redistribute Google platform-tools. If ADB workflows are needed, use a system Android SDK `adb` from the host and keep it on `PATH`. Add an Apache-2.0 `android-tools` dependency only after it resolves for `linux-64`, `osx-arm64`, and `win-64`.

### Standalone prebuilt binaries

1. Place the executable under `kilo-kit/bin/<platform>/`.
2. Set executable permissions on Unix source files. The current OpenCode CLI is v2.4.3; update `README.md`, `CONTRIBUTING.md`, and `THIRD_PARTY_NOTICES.md` when the version changes.
3. `build.ps1` writes POSIX modes for all zips; `build.sh` chmods staged `bin/<platform>/*` before zipping.
4. Add the license to `kilo-kit/licenses/` and update `THIRD_PARTY_NOTICES.md`; regenerate `licenses/pypi-packages-manifest.txt` if PyPI dependencies change.
5. If the binary needs shared libraries, place them beside the executable and update the launcher paths or the generated `isolated-env.md`.
6. On macOS, clear the quarantine flag after copying new binaries. See the macOS quick start in `README.md`.

### Node, Python, and MCP servers

1. Place Node install trees under `kilo-kit/opt/<component>-<platform>/`.
2. Extend both `build.ps1` and `build.sh` so `opt/<component>-<platform>` is copied to `_internal/opt/<component>` and `.bin` directories are stripped.
3. Install native and cross-platform trees with `npm install --prefix ... --os=<os> --cpu=<cpu>`. Native packages should be built on the target OS when possible.
4. Declare Python packages in `[pypi-dependencies]` or `[feature.re.pypi-dependencies]` so `pixi-pack` bundles wheels. Prefer wheels over source distributions.
5. Register the server in `base_config` in `kilo-kit/scripts/tpl_core.py`. Both `.kilo/kilo.jsonc` and `.kilo-cache/opencode.json` are generated from that single definition.
6. Default new servers to `"enabled": false` unless they are lightweight and required for every task. Use `"timeout": 300000` for heavy cold starts.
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

- Run `python -m py_compile kilo-kit/scripts/tpl_core.py`.
- Run `PSParser::Tokenize` over every `.ps1` file, including `scripts/launch-env.ps1` and both launcher scripts.
- Run `bash -n` over `build.sh`, `init.sh`, `kilo-tpl`, `oc`, `scripts/launch_env.sh`, and the top-level `kilo`.
- Confirm UTF-8 without BOM for scripts, rules, and public documentation.
- Confirm public documentation is written in English; upstream legal texts may contain non-ASCII characters.
- Confirm Unix scripts use LF line endings.

### Pack verification

- List the six packs in `kilo-kit/packs/`.
- Run `python scripts/verify_licenses.py`; it must pass with no `mkl` archives and no missing license records.
- Decode the `full` packs and confirm `channel/<platform>/openjdk-25.*` is present and `openjdk-21` is absent.
- Confirm bundled `clang` is present in the full environment.
- Confirm the `markitdown` extras are present in the lockfile.
- Confirm `licenses/pypi-packages-manifest.txt` lists every packed wheel.

### Zip structure and permissions

- Confirm every zip entry uses `/`, never `\`.
- Confirm **no** entry starts with `kilo-kit/user/` or `kilo-kit/_internal/user/`, and that no API key or login cache leaks into any archive.
- Confirm every archive contains `templates/user.env.example`, `templates/user-config.example.json`, and `_internal/scripts/tpl_core.py`.
- Confirm every archive contains `_internal/THIRD_PARTY_NOTICES.md` and `_internal/SOURCE_OFFER.md`.
- Confirm the OpenCode CLI version is v2.4.3 and `_internal/bin/<platform>/opencode` (or `opencode.exe`) is present.
- Confirm every archive contains `_internal/opt/jadx/bin/jadx`, `_internal/opt/jadx/LICENSE`, and `_internal/opt/jadx/NOTICE`.
- For Linux and macOS zips, confirm `kilo`, `Start-Kilo.command`, `init.sh`, `kilo-tpl`, `oc`, `bin/<platform>/*`, `remote-bin/*`, `opt/jadx/bin/jadx*`, and `opt/ghidra/support/analyzeHeadless` have POSIX `+x`.
- Confirm all Unix scripts are LF-only and BOM-free.
- Compare entry sets between `build.ps1` and `build.sh` output; they must match.
- Confirm every platform zip has a root `.cbmignore` that excludes `opt/`.
- Verify that `kilo-kit-win-64.zip.001` and `.002` concatenate successfully and match the checksums in `dist/SHA256SUMS.txt`.

### Runtime smoke test

- Extract the zip to a temporary directory outside the repository.
- Run `init`/`full`, then `kilo-tpl sync`.
- Confirm `.kilo/kilo.jsonc`, `.kilo-cache/opencode.json`, and `.kilo/rules/isolated-env.md` exist.
- Confirm `cbm` indexes under `.kilo-cache/cbm` and `.kilo-cache/cbm-rt` with no host-cache changes.
- Enable `rea`, call `rea_binary_session`, `rea_open_binary`, `rea_binary_overview`, `rea_analyze_function`, `rea_xrefs`, and `rea_close_binary`, then disable it.
- Run `oc mcp list` / `oc.ps1 mcp list`.
- Run `clean` and remove the temporary directory.

### v1.1 personal-space smoke test

- Point `KILO_USER_DIR` at a temporary directory.
- Launch `kilo run` in an empty project and confirm `.kilo/kilo.jsonc` and `.kilo-cache/opencode.json` appear without an explicit `apply`, and that XDG variables point under `<user_dir>/data/`.
- Put `FOO=from-file` in `<user_dir>/.env`, run with `FOO` already set in the host environment, and confirm the host value survives; repeat with `FOO` unset and confirm it is exported. Confirm quoted values are unquoted and comments are ignored.
- Put `_comment`, `model`, `{"mcp": {"rea": {"enabled": true}}}`, and an `instructions` entry into `<user_dir>/config.json`; confirm `_comment` disappears, `model` wins, `rea` keeps its builtin `type`/`command`/`timeout`/environment while `enabled` becomes `true`, and the custom rule is appended before `.kilo-hybrid.md` in OpenCode.
- Add a misspelled MCP entry such as `{"mcp": {"reaa": {"enabled": true}}}`; confirm sync warns and omits it. Confirm `.kilo/kilo.jsonc` has no builtin rule paths and omits `instructions` when there are no user/hybrid entries.
- Introduce a JSON syntax error and confirm sync prints the file, line, and column and writes nothing.
- Run `kilo-tpl hybrid`, confirm `.kilo-hybrid.md` is created once and never overwritten, and that both generated configs list it last in `instructions`.
- Run `kilo-tpl clean`, confirm generated files and the legacy `.kilo-hybrid.env` are removed while `.kilo-hybrid.md` and the user directory remain.
- Delete the temporary project and temporary user directory.

### v1.1.1 cross-filesystem smoke test

- On WSL2, run sync in a project under `/mnt/c`; confirm `.kilo-cache` is a symlink to `/tmp/$USER/kilo-cache-<hash>` and `/tmp/$USER` has mode `700`.
- Delete the `/tmp` target and sync again; confirm the target is recreated without error. Replace the symlink with a real `.kilo-cache/` directory and sync; confirm it becomes a symlink again.
- Repeat in a native ext4/APFS project; `.kilo-cache` must stay a real directory.
- Run `kilo-tpl` and `oc` from a kit extracted under `/mnt/c`; both must exit with the clear native-filesystem error.
- Confirm a kit on a native ext4/xfs path (including a real `/mnt/data` mount) passes; the check must use the detected filesystem type, not a `/mnt/*` string match.
- Unit-test the macOS branch with sample `mount` output: APFS/local passes, `nfs`/`smbfs` blocks, and GNU `stat -c` is never called on Darwin.
- Run `python -m unittest discover -s tests`; confirm a 150-character project path still yields a POSIX `CBM_RUNTIME_DIR` under 103 bytes and two projects get distinct directories.

### Documentation and release data

- Do not hardcode artifact sizes or checksums in Markdown. The build scripts generate `dist/SHA256SUMS.txt` from the archives they produce, and release notes should point to that file.
- If `kilo-kit/launcher/README.txt` changes, rebuild only the zips with `build.ps1`; do not re-run `pixi-pack`.
- Keep build and pack logs in temporary files; do not commit full logs.

## 6. Release checklist

1. Update `pixi.toml` and run `pixi lock`.
2. Rebuild the six packs with `pixi-pack`.
3. Copy `pixi.lock` to `kilo-kit/licenses/pixi.lock` and regenerate `kilo-kit/licenses/pypi-packages-manifest.txt`.
4. Run `python scripts/verify_licenses.py`; do not release if it fails.
5. Update `kilo-kit/launcher/README.txt` if the quick start changed.
6. Run `build.ps1` or `build.sh`.
7. Run the syntax, encoding, pack, zip, and runtime checks above.
8. Confirm `dist/SHA256SUMS.txt` was regenerated by the build script and that no artifact sizes or checksums are hardcoded in Markdown.
9. Confirm no release archive contains `kilo-kit/user/` or login state, and that `kilo-kit-vendor-assets.zip` was built without `kilo-kit/user/`.
10. Confirm every release archive contains `_internal/THIRD_PARTY_NOTICES.md`, `_internal/SOURCE_OFFER.md`, the OpenCode v2.4.3 binary, and the license texts for Microsoft, FreeType, SQLite, LIEF, markitdown, Magika, FlatBuffers, and cobble.
11. Confirm every release archive contains the expected `_internal/opt/ghidra/Ghidra/Features/Decompiler/os/mac_arm_64/decompile` executable.
12. Confirm every release archive contains `_internal/opt/jadx/bin/jadx`, `_internal/opt/jadx/LICENSE`, and `_internal/opt/jadx/NOTICE`, and that `kilo-kit-vendor-assets.zip` contains the same jadx tree with its license files.
13. Publish the four dist/*.zip files (the three platform bundles plus kilo-kit-vendor-assets.zip).
