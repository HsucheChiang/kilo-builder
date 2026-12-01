# kilo-builder

`kilo-builder` builds and ships `kilo-kit`, an offline-first embedded AI development kit for Windows, Linux, and macOS. The kit contains the toolchains, rules, MCP servers, and launchers needed to work on firmware, C/C++ code, and reverse-engineering tasks without installing host dependencies.

## Core features

- **100% offline-first**: all runtimes, compilers, document tools, and MCP servers required by the default workflows ship inside the kit. No network access is required for toolchain use; optional host tools such as `adb` are called out separately.
- **Zero host pollution**: project caches, indexes, daemon locks, and temporary state stay under the project `.kilo-cache/` directory (on NFS/9p it is linked to `/tmp/$USER`); personal data stays inside the kit's `user/` folder.
- **Single personal space**: API keys, custom providers, private MCP servers, and native login caches all live in `kilo-kit/user/` and survive kit upgrades.
- **Integrated code graph and reverse engineering**: `cbm` (`codebase-memory-mcp`) indexes the project, while `rea` adds Ghidra decompilation, cross-references, and binary analysis through MCP.
- **Native Windows, Linux, and macOS support**: one build pipeline produces native `win-64`, `linux-64`, and `osx-arm64` release archives with POSIX-safe permissions.

## Architecture overview

Every release is three minimal blocks:

- **Read-only tool base** (`bin/`, `opt/`, `env/`, `rules/`, packaged under `_internal/`): the isolated toolchain, MCP binaries, agent rules, and Ghidra/REA trees. Nothing is installed into the host system.
- **Single mutable personal space** (`kilo-kit/user/`, or the directory named by `KILO_USER_DIR`): holds `.env` (any `KEY=VALUE` API keys), `config.json` (custom providers, models, MCP servers), and `data/` (native Kilo/OpenCode login and state caches). Everything personal is confined here.
- **Optional per-project collaboration** (`.kilo-hybrid.md` in a project root): plain Markdown notes about remote build hosts and development boards. No JSON schema, safe to commit.

Project output stays in the project: `.kilo/` (agent config and rules) and `.kilo-cache/` (indexes, runtime locks, remote artifacts). When the project lives on NFS or 9p, `.kilo-cache` is a symlink to `/tmp/$USER/kilo-cache-<hash>`. Delete the kit folder and no host trace remains.

The whole template logic is one standard-library Python 3 script, `_internal/scripts/tpl_core.py`. `kilo-tpl` and `kilo-tpl.ps1` are thin forwarders to it, so Windows and Linux/macOS can never drift apart.

### Directory layout

```text
kilo-kit/
|-- kilo.cmd / kilo / Start-Kilo.command
|-- templates/                  Example user.env and user-config.json
|-- _internal/
|   |-- bin/<platform>/          opencode and codebase-memory-mcp
|   |-- env/                     Extracted offline environment after first launch
|   |-- opt/                     Ghidra, jadx, and REA Node trees
|   |-- packs/                   Six self-extracting offline packs
|   |-- rules/                   embedded-core.md and re-tools.md
|   |-- scripts/                 tpl_core.py and launch environment helpers
|   |-- licenses/                License texts, pixi.lock, and PyPI manifest
|   |-- THIRD_PARTY_NOTICES.md
|   `-- SOURCE_OFFER.md
`-- user/                        Personal space (created on first use; never packaged)
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for the complete repository layout and build pipeline.

## Start in 30 seconds (zero config)

### Windows: reassemble the split archive first

The Windows release is larger than 2 GiB, so GitHub Releases publishes it as two byte-for-byte parts. Reassemble the archive before extracting it, then verify the result against `dist/SHA256SUMS.txt` or the checksum block below.

PowerShell:

```powershell
$out = [IO.File]::Create("$PWD\kilo-kit-win-64.zip")
foreach ($part in ".001", ".002") {
    $in = [IO.File]::OpenRead("$PWD\kilo-kit-win-64.zip$part")
    $in.CopyTo($out)
    $in.Dispose()
}
$out.Dispose()
Get-FileHash .\kilo-kit-win-64.zip -Algorithm SHA256
```

Command Prompt:

```bat
copy /b kilo-kit-win-64.zip.001 + kilo-kit-win-64.zip.002 kilo-kit-win-64.zip
certutil -hashfile kilo-kit-win-64.zip SHA256
```

macOS or Linux:

```bash
cat kilo-kit-win-64.zip.001 kilo-kit-win-64.zip.002 > kilo-kit-win-64.zip
shasum -a 256 kilo-kit-win-64.zip
```

With 7-Zip, open `kilo-kit-win-64.zip.001` and choose **Extract**; 7-Zip automatically appends the `.002` part. Do not rename the parts.

The joined file must be exactly **2,181,736,338 bytes** with SHA-256 `4e0a8e7cfbbe97ce15afd023c2fe074de3665d2def8e1b20cedbace63c919931`. The original `.001` and `.002` files remain available for GitHub Releases uploads; do not delete them after joining.

### Windows (PowerShell)

```powershell
New-Item -ItemType Directory -Force C:\kilo-kit | Out-Null
tar.exe -xf .\kilo-kit-win-64.zip -C C:\kilo-kit
$Kit = "C:\kilo-kit\kilo-kit"

Set-Location C:\path\to\project
& "$Kit\kilo.cmd" run      # first run extracts the environment, syncs, then starts the CLI
& "$Kit\kilo.cmd" vscode   # sync + open the VS Code workspace
```

### Linux

```bash
unzip -q kilo-kit-linux-64.zip -d "$HOME/kilo-kit"
KIT="$HOME/kilo-kit/kilo-kit"

cd /path/to/project
"$KIT/kilo" run      # first run extracts the environment, syncs, then starts the CLI
"$KIT/kilo" vscode   # sync + open the VS Code workspace
```

### macOS

```bash
unzip -q kilo-kit-osx-arm64.zip -d "$HOME/kilo-kit"
KIT="$HOME/kilo-kit/kilo-kit"
xattr -dr com.apple.quarantine "$KIT"

cd /path/to/project
"$KIT/kilo" run
"$KIT/kilo" vscode
```

### WSL2 / NFS cross-filesystem note

Extract `kilo-kit` into the WSL2/Linux native filesystem (for example `~/dev`), not under `/mnt/c` (9p), and use native `unzip`. The entry-point precheck detects the actual filesystem type and blocks only `9p`/NFS/SMB paths with a clear error, so native ext4/xfs mounts such as `/mnt/data` are allowed. Projects may live on `/mnt/c` or NFS: `kilo-tpl sync` detects `nfs`/`nfs4`/`9p` and links `.kilo-cache` to `/tmp/$USER/kilo-cache-<hash>` automatically (recreated on every sync), while native ext4/APFS projects keep `.kilo-cache` in place.

No configuration is required to start. Every launch of `kilo`, `kilo.cmd`, or the raw CLI (`_internal/oc` on Linux/macOS, `oc.ps1` on Windows) first resolves the personal space, isolates native login/state under `user/data/`, imports `user/.env` when it exists, and runs an idempotent template sync before the main program starts. Interactive login is stored once and reused in every project.

`doctor` reports the active profile, user dir, environment readiness, bundled `clang`, and MCP paths. `full` extracts the full profile. `run` and `vscode` sync automatically; `_internal/kilo-tpl sync` (Windows: `_internal\kilo-tpl.ps1 sync`) runs a sync without launching anything, and `apply` remains an alias.

## Personal customization (any provider, private MCP)

Copy the shipped templates into the personal space:

```bash
cd "$KIT"
mkdir -p user
cp templates/user.env.example user/.env
cp templates/user-config.example.json user/config.json
```

Windows:

```powershell
Set-Location "C:\kilo-kit\kilo-kit"
New-Item -ItemType Directory -Force user | Out-Null
Copy-Item templates\user.env.example user\.env
Copy-Item templates\user-config.example.json user\config.json
```

- **Any API key works.** `user/.env` is imported verbatim: every valid `KEY=VALUE` line is exported, with no vendor allow-list and no `kilo_*` naming convention. Blank lines and `#` comments are ignored, and quoted values are unquoted. Host terminal variables always win; the file never overwrites an inherited variable.
- **Any OpenAI/Anthropic-compatible endpoint works.** Declare it under `provider` in `user/config.json` with a `baseURL`, and reference the secret with `{env:VARIABLE}` so the key stays in `.env`:
  ```json
  {
    "provider": {
      "my-gateway": {
        "npm": "@ai-sdk/openai-compatible",
        "options": { "baseURL": "https://llm.example.com/v1", "apiKey": "{env:CUSTOM_LLM_KEY}" },
        "models": { "my-model": { "name": "My Model" } }
      }
    },
    "model": "my-gateway/my-model"
  }
  ```
- **Private MCP servers work too.** `mcp` objects use Deep Merge: declare only the fields you change, and arrays such as `command` are replaced rather than concatenated. For example `{"mcp": {"rea": {"enabled": true}}}` enables `rea` while keeping the builtin `type`, `command`, `timeout`, and environment.
- **Toggle builtin MCP servers in one line.** Set a name to boolean `false` to remove it, or `true` to keep the builtin definition. Use `{"enabled": false}` to keep the entry present but disabled, for example `"mcp": { "rea": false }` on a light machine. Delete the line to restore the default.
- **Incomplete MCP entries are skipped.** A block without `type`, a `local` block without `command`, or a `remote` block without `url` prints a warning and is not written, so a typo such as `mcp.reaa` cannot crash OpenCode.
- Keys starting with `_` (such as `_comment`) are ignored. Top-level fields like `model` and `permission` override the builtin defaults. Custom `instructions` are preserved: OpenCode appends them after the builtin rules, while `.kilo/kilo.jsonc` relies on Kilo Code's automatic `.kilo/rules` loading.

Changes take effect the next time you run `kilo`/`oc`; there is no manual `apply` step. `KILO_USER_DIR` can point the whole personal space at an external folder, for example a synced drive shared by several machines.

## Hybrid mode (remote build host + boards)

`kilo-tpl hybrid` creates `.kilo-hybrid.md` in the project root when it is missing, then syncs the project. It never overwrites an existing file, so the notes stay under your control.

```bash
"$KIT/_internal/kilo-tpl" hybrid            # create the template in the current project
"$KIT/_internal/kilo-tpl" hybrid buildbox /home/me/bsp   # seed host/path values
```

```markdown
# Hybrid Mode: Remote Build Host & Boards

- Remote build host (SSH): `ssh buildbox "cd ~/bsp && make -j8"` - run heavy builds where the toolchain lives.
- Linux board (SSH): `ssh root@board.local` - deploy modules and read `dmesg` on the target.
- Android board (ADB, host-provided `adb`): `adb -s SERIAL push out/app /data/local/tmp/ && adb shell /data/local/tmp/app`.
- Copy remote artifacts into `.kilo-cache/remote/` before local `rea`/`llvm-*` analysis (`scp` or `adb pull`).
```

The file is listed in `instructions` for both configs: OpenCode puts it after the builtin rules and any custom rules from `user/config.json`, while `.kilo/kilo.jsonc` lists only user/hybrid entries because Kilo Code loads `.kilo/rules` automatically. Edit it in plain Markdown: describe each host, how to reach it, and which commands run where. Agents then split work naturally: local `clang`/`cppcheck`/`rea` on pulled artifacts, remote SSH/ADB for builds, flashing, and logs. The shipped `re-tools.md` rule enforces pulling remote `.ko`/`.so`/firmware into `.kilo-cache/remote/` before local analysis.

## Upgrading across versions

The kit is read-only and the personal space is separate, so upgrades are a copy operation:

1. Extract the new release next to the old kit.
2. Copy the old `user/` folder into the new kit root (or keep using `KILO_USER_DIR` pointed at an external fixed directory).
3. Delete the old kit.

API keys, custom `config.json`, private MCP servers, and native login state in `user/data/` carry over unchanged. Release archives exclude `user/` entirely, so extracting a new version over an existing folder never deletes your personal space.

## VS Code and MCP servers

Open `kilo.code-workspace` after a sync, or use `kilo vscode`. In VS Code, open **Agent Behaviour -> MCP Servers**.

- `cbm` is enabled by default. It stores its index under `.kilo-cache/cbm`. On POSIX the daemon socket directory is kept outside the project to stay under the 103-byte `AF_UNIX` limit: Linux uses `$XDG_RUNTIME_DIR/kc/<hash8>` when available, otherwise `/tmp/kc-<uid>/<hash8>`; macOS always uses `/tmp/kc-<uid>/<hash8>`. Windows keeps `.kilo-cache/cbm-rt`.
- `rea` is disabled by default (`"enabled": false`) to preserve the model context window. Enable it only for deep Ghidra/JDK 25 work from `oc` `/mcp` or with `{"mcp": {"rea": {"enabled": true}}}` in `user/config.json`, then disable it again.
- Start ELF triage with `llvm-readelf`, `llvm-nm`, and `llvm-objdump`; escalate to `rea` only for C pseudocode, structure offsets, `vtable` resolution, or stripped-function recovery, and only on Linux/WSL2/macOS.
- Fatal `rea` errors (`"retryable": false`, `target_format_unsupported`, `capability_unavailable`, `provider_unavailable`, timeout) are never retried; fall back to `llvm-tools` or report the environment limit. Only parameter/state mistakes may be fixed and retried once.
- On Windows, local `rea` Ghidra supports native PE and DOS MZ binaries. To decompile Linux/Android ELF (`.so`/`.o`) binaries, run `rea` on Linux or describe the remote host in `.kilo-hybrid.md`; on native Windows use `llvm-tools` instead.
- Cold-start note: the first `rea_binary_session` call can report `runtime_unavailable` while the 5 s Java probe warms up. The template sets `REA_GHIDRA_STARTUP_TIMEOUT_MS=120000` and a 300000 ms MCP timeout; warm runs finish in under a second.
- The upstream OpenCode CLI v2.4.3 reads `.kilo-cache/opencode.json`; do not create a project-root `opencode.json`.

## Profiles

| Profile | Use case | Included |
|---|---|---|
| `core` | Embedded C/C++, code review, document conversion | `ripgrep`, `fd-find`, `jq` (Windows: `gojq`), `ast-grep`, `cppcheck`, `poppler`, `pandoc`, Python 3.11, `pandas`, `openpyxl`, `python-docx`, `python-pptx`, `pyserial`, `markitdown` with `docx/pdf/pptx/xlsx` extras |
| `full` | Reverse engineering, decompilation, REA MCP | Everything in `core` plus Node.js 22, OpenJDK 25, `llvm-tools`, bundled `clang`, `pyelftools`, `capstone`, `binwalk` and `dtc` (Linux/macOS), Ghidra, `jadx` 1.5.7, and `rea-agents` |

The bundled `clang` supports `-fsyntax-only`, `-E`, and native or cross-target `-c`/`-S` output. The resulting `.o`/`.s` files can be inspected with `llvm-objdump` and Ghidra. On Windows, linking a full `.exe` is optional; `-c` is sufficient for isolated ABI and structure-offset checks.

The `full` profile also bundles `jadx` 1.5.7 (Apache-2.0) without a JRE at `_internal/opt/jadx`; `jadx`/`jadx.bat` are on `PATH` and `JADX_OPTS` defaults to `-Xmx4g`. `adb` is not bundled: conda-forge does not publish an Apache-2.0 `android-tools` package for all three platforms. If you need ADB workflows, install platform-tools from your system Android SDK and keep `adb` on `PATH`; the kit does not ship a proprietary Google platform-tools binary.

The `osx-arm64` release ships a native macOS arm64 Ghidra decompiler, so Apple Silicon users get decompilation without Rosetta.

## Toolchain reference

| Command | Purpose | Platforms |
|---|---|---|
| `opencode` / `opencode.exe` | OpenCode/Kilo CLI v2.4.3; syncs the project and starts an interactive session | All |
| `rg` (`ripgrep`) | Fast literal and regular-expression text search | All |
| `fd` (`fd-find`) | Fast file discovery by name or pattern | All |
| `ast-grep` (`sg`) | Syntax-aware structural search and rewrites | All |
| `jq` | JSON query and transformation | Linux, macOS |
| `gojq` | jq-compatible JSON query and transformation | Windows |
| `jadx` / `jadx.bat` | APK, DEX, and JAR decompilation; `JADX_OPTS=-Xmx4g` by default | Full profile |
| `pyelftools` | Python ELF parsing library for sections, symbols, and relocations | Full profile |
| `capstone` | Python disassembly library for lightweight instruction-level triage | Full profile |
| `llvm-readelf`, `llvm-nm`, `llvm-objdump` | Native ELF inspection, symbol listing, and disassembly | All |
| `clang` | Syntax checks, macro expansion, and native or cross-target object/assembly output | Full profile |
| `binwalk` | Firmware image inspection and extraction | Linux, macOS (full profile) |
| `dtc` | Device-tree source and blob inspection | Linux, macOS (full profile) |
| `cbm` | Project code graph and symbol/call-path queries through MCP | All |
| `rea` | Ghidra-backed decompilation and cross-reference analysis through MCP | Full profile |
| `adb` | Android device access; **not bundled**, use a system Android SDK/platform-tools installation | Host-provided |

`jq` is not published for Windows on conda-forge, so the Windows environment exposes the compatible `gojq` command instead. `adb` is intentionally not bundled because conda-forge does not provide an Apache-2.0 `android-tools` package for all three platforms; install platform-tools from your system Android SDK and keep it on `PATH` if you need ADB workflows.

## Troubleshooting

- **Windows archive will not extract.** Join `.001` and `.002` first, then verify the exact byte count and SHA-256 in the split-archive section. Extract with `tar.exe -xf`, PowerShell `Expand-Archive`, or 7-Zip.
- **The kit refuses to start on WSL2, NFS, or SMB.** Extract the kit into a native Linux filesystem such as `~/dev`; do not run it from `/mnt/c` or a network share. Projects themselves may remain on those filesystems because sync relocates `.kilo-cache` automatically.
- **macOS reports an unidentified developer or quarantine warning.** Run `xattr -dr com.apple.quarantine "$KIT"` once after extraction.
- **`jq` is missing on Windows.** Use `gojq` instead; both accept the same query syntax for the JSON workflows covered by the kit.
- **`adb` is missing.** It is not shipped in the kit. Install Android platform-tools from your system SDK and ensure `adb` is on `PATH`; Xilinx/SoC vendor tools that bundle their own ADB also work.
- **`jadx` fails with a memory error.** Set `JADX_OPTS` explicitly, for example `JADX_OPTS="-Xmx8g"` on a large APK. The default is `-Xmx4g`.
- **A license or MKL check fails during a build.** Inspect the reported archive and run `python scripts/verify_licenses.py` directly; release builds intentionally refuse to continue until the record or missing text is fixed.
- **The checksum does not match.** Re-download the artifact and compare against `dist/SHA256SUMS.txt`; for Windows, confirm that both split parts came from the same release.

## Release artifact sizes

Sizes are from the verified local build. Minor differences are expected between packaging tools.

| Artifact | Bytes | Size |
|---|---:|---:|
| `kilo-kit/packs/kilo-core-win-64.ps1` | 301,701,528 | 287.72 MiB |
| `kilo-kit/packs/kilo-core-linux-64.sh` | 341,558,917 | 325.74 MiB |
| `kilo-kit/packs/kilo-core-osx-arm64.sh` | 275,657,101 | 262.89 MiB |
| `kilo-kit/packs/kilo-full-win-64.ps1` | 1,312,958,872 | 1,252.14 MiB (1.22 GiB) |
| `kilo-kit/packs/kilo-full-linux-64.sh` | 819,456,985 | 781.50 MiB |
| `kilo-kit/packs/kilo-full-osx-arm64.sh` | 680,314,593 | 648.80 MiB |
| `dist/kilo-kit-win-64.zip` | 2,181,736,338 | 2.03 GiB (2,080.66 MiB) |
| `dist/kilo-kit-linux-64.zip` | 1,775,657,339 | 1.65 GiB (1,693.40 MiB) |
| `dist/kilo-kit-osx-arm64.zip` | 1,663,689,105 | 1.55 GiB (1,586.62 MiB) |
| `dist/kilo-kit-vendor-assets.zip` | 1,450,209,997 | 1.35 GiB (1,383.03 MiB) |
| `dist/kilo-kit-win-64.zip.001` | 1,992,294,400 | 1,900.00 MiB |
| `dist/kilo-kit-win-64.zip.002` | 189,441,938 | 180.66 MiB |

SHA-256 checksums for the current verified build:

```text
4e0a8e7cfbbe97ce15afd023c2fe074de3665d2def8e1b20cedbace63c919931  kilo-kit-win-64.zip
fddbb0525300f47f4b90474200960b8feb340047621529cc9455ecca8384a027  kilo-kit-linux-64.zip
71dbab1ab66f3b91860a2e0f7c9f22154ec4f1252a66333cfc0d352652002563  kilo-kit-osx-arm64.zip
ecd5f7d04edd3ae34a4463ecff1bb0af7ea5c3782dd0c10142c9c223c9c64bd6  kilo-kit-vendor-assets.zip
cf73466fe5268e7f0a188b349ed0be2c729c68d92d9578c7264f01c70d1d911f  kilo-kit-win-64.zip.001
f49ff62da55cd0b65a28575ff232b02c74f901ee0f14d5fa5c5325221df867e7  kilo-kit-win-64.zip.002
```

These values must match `dist/SHA256SUMS.txt`. The `.001` and `.002` files are transport parts for the 2.03 GiB Windows archive; the complete `kilo-kit-win-64.zip` is also published for direct use.

## Managing project files

- **Managed files**: `.kilo/kilo.jsonc`, `.kilo-cache/opencode.json`, `kilo.code-workspace`, and the managed rule files (`embedded-core.md`, `re-tools.md` in the full profile, `isolated-env.md`) are overwritten by every sync. Keep personal changes in `user/` and project-specific notes in `.kilo-hybrid.md`.
- **Custom rules**: add `.kilo/rules/<name>.md`; sync does not delete unknown rule files. To have them listed explicitly in `instructions`, put them in `user/config.json` as `instructions` entries (relative paths resolve against the kit root).
- **IDA backend**: set `REA_IDA_MCP_CONFIG` to an absolute IDA MCP registration JSON in the `rea.environment` block of `user/config.json`, enable `rea` for the session, then disable it again.
- **Cleanup**: run `kilo-tpl clean` (Unix) or `kilo-tpl.ps1 clean` (Windows), or use `kilo clean`. This removes generated project files and caches without touching `user/` or `.kilo-hybrid.md`.

## Building from source

Install the build tools on the packaging host:

- `pixi` and `pixi-pack` 0.7.x.
- Python 3 on Windows for `build.ps1` (it writes POSIX modes into all release zips).
- `zip` on Linux/macOS for `build.sh`.
- Node.js 22 only when building `opt/<pkg>-<platform>` Node trees.

On Ubuntu/WSL2, `sudo` may be unavailable. Install a user-local `zip` instead:

```bash
mkdir -p "$HOME/.local/zip-local" && cd "$HOME/.local/zip-local"
apt-get download zip && dpkg-deb -x zip_*.deb root
export PATH="$HOME/.local/zip-local/root/usr/bin:$PATH"
```

Before building, download `kilo-kit-vendor-assets.zip` from the GitHub Releases page and extract it to the repository root. This restores `kilo-kit/bin/`, `kilo-kit/opt/`, `kilo-kit/licenses/`, `kilo-kit/THIRD_PARTY_NOTICES.md`, and `kilo-kit/SOURCE_OFFER.md`, which are intentionally excluded from Git. `kilo-kit/packs/` ships inside the platform bundles. Verify the archive:

```text
SHA256: ECD5F7D04EDD3AE34A4463ECFF1BB0AF7EA5C3782DD0C10142C9C223C9C64BD6
```

The build scripts stop with a clear error if either directory is missing.

Build the six offline packs:

```bash
pixi lock

pixi-pack . -e core -p win-64    -o kilo-kit/packs/kilo-core-win-64.ps1    --create-executable
pixi-pack . -e core -p linux-64  -o kilo-kit/packs/kilo-core-linux-64.sh   --create-executable
pixi-pack . -e core -p osx-arm64 -o kilo-kit/packs/kilo-core-osx-arm64.sh  --create-executable
pixi-pack . -e full -p win-64    -o kilo-kit/packs/kilo-full-win-64.ps1    --create-executable
pixi-pack . -e full -p linux-64  -o kilo-kit/packs/kilo-full-linux-64.sh   --create-executable
pixi-pack . -e full -p osx-arm64 -o kilo-kit/packs/kilo-full-osx-arm64.sh  --create-executable
```

Sync the shipped lockfile and package the release zips:

```powershell
Copy-Item -Force .\pixi.lock .\kilo-kit\licenses\pixi.lock
.\build.ps1
```

```bash
cp -f pixi.lock kilo-kit/licenses/pixi.lock
./build.sh
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for the repository layout, upgrade checkpoints, adding new tools or MCP servers, and the full pre-release verification checklist.

## Roadmap

- **v1.0.0** (shipped): offline `core`/`full` packs, three native platforms, project template, VS Code workspace, hybrid remote workspace.
- **v1.1.0** (complete):
  - One cross-platform engine, `kilo-kit/scripts/tpl_core.py`, with `sync` and `hybrid` subcommands; `kilo-tpl` and `kilo-tpl.ps1` are thin forwarders.
  - Single personal space at `kilo-kit/user/` (override with `KILO_USER_DIR`) for `.env`, `config.json`, and native `data/`.
  - Automatic, idempotent sync before every `kilo`/`oc` launch; no manual `apply` needed.
  - Generic `KEY=VALUE` environment passthrough with no vendor allow-list, host variables always winning.
  - Plain-Markdown hybrid notes in `.kilo-hybrid.md`, mounted into both generated configs.
  - Compilation-database fallback and remote-binary pull rules in the shipped rule set.
  - User templates, `user/` excluded from Git and from all release archives.
- **v1.1.1** (complete):
  - Deep Merge for `user/config.json` MCP overrides; incomplete MCP entries warn and are skipped.
  - `.kilo/kilo.jsonc` no longer duplicates auto-loaded rule paths; OpenCode keeps them.
  - 300000 ms MCP timeouts and `REA_GHIDRA_STARTUP_TIMEOUT_MS=120000`; `rea` stays disabled by default.
  - NFS/9p projects link `.kilo-cache` to `/tmp/$USER`; Unix entry points reject 9p/NFS/SMB kits (not arbitrary `/mnt/*` paths) with a clear message.
  - `re-tools.md` uses `rea_*` tool names with a tiered llvm/rea workflow and conditional retry circuit breaker.
- **Next**: evaluate per-project remote artifact caching and additional rule packs.

## Licensing and source offer

The build scripts, launchers, and configuration templates in `kilo-builder` are licensed under the MIT License - see the [LICENSE](LICENSE) file for details. Third-party binaries and packages bundled in `kilo-kit` remain governed by their respective upstream licenses. The Windows UCRT and Visual C++ runtime are Microsoft system runtime components covered by their own Microsoft license terms. See `kilo-kit/THIRD_PARTY_NOTICES.md`, `kilo-kit/SOURCE_OFFER.md`, `kilo-kit/licenses/pixi.lock`, and `kilo-kit/licenses/pypi-packages-manifest.txt` for complete attribution and source-offer records. Intel MKL is not bundled; Windows BLAS/LAPACK use OpenBLAS. The kit also ships `.cbmignore` at its root and excludes `opt/` from codebase-memory-mcp indexing.