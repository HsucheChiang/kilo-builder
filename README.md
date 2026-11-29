# kilo-builder

`kilo-builder` builds and ships `kilo-kit`, an offline-first embedded AI development kit for Windows, Linux, and macOS. The kit contains the toolchains, rules, MCP servers, and launchers needed to work on firmware, C/C++ code, and reverse-engineering tasks without installing host dependencies.

## Core features

- **100% offline-first**: all runtimes, compilers, document tools, and MCP servers ship inside the kit. No network access is required at run time.
- **Zero host pollution**: project caches, indexes, daemon locks, and temporary state stay under the project `.kilo-cache/` directory.
- **Integrated code graph and reverse engineering**: `cbm` (`codebase-memory-mcp`) indexes the project, while `rea` adds Ghidra decompilation, cross-references, and binary analysis through MCP.
- **Native Windows, Linux, and macOS support**: one build pipeline produces native `win-64`, `linux-64`, and `osx-arm64` release archives with POSIX-safe permissions.

## End-user quick start

Download the release zip for your platform and extract it. The zip contains a `kilo-kit/` directory; use that directory as the kit root.

### Windows (PowerShell)

```powershell
New-Item -ItemType Directory -Force C:\kilo-kit | Out-Null
tar.exe -xf .\kilo-kit-win-64.zip -C C:\kilo-kit
$Kit = "C:\kilo-kit\kilo-kit"

Set-Location C:\path\to\project
& "$Kit\kilo.cmd" doctor
& "$Kit\kilo.cmd" full
& "$Kit\_internal\kilo-tpl.ps1" apply
& "$Kit\kilo.cmd" run      # apply + launch the CLI
& "$Kit\kilo.cmd" vscode   # apply + open VS Code
```

### Linux

```bash
unzip -q kilo-kit-linux-64.zip -d "$HOME/kilo-kit"
KIT="$HOME/kilo-kit/kilo-kit"

cd /path/to/project
"$KIT/kilo" doctor
"$KIT/kilo" full
"$KIT/_internal/kilo-tpl" apply
"$KIT/kilo" run      # apply + launch the CLI
"$KIT/kilo" vscode   # apply + open VS Code
```

### macOS

```bash
unzip -q kilo-kit-osx-arm64.zip -d "$HOME/kilo-kit"
KIT="$HOME/kilo-kit/kilo-kit"
xattr -dr com.apple.quarantine "$KIT"

cd /path/to/project
"$KIT/kilo" doctor
"$KIT/kilo" full
"$KIT/_internal/kilo-tpl" apply
"$KIT/kilo" run      # apply + launch the CLI
"$KIT/kilo" vscode   # apply + open VS Code
```

`doctor` reports the active profile, environment readiness, bundled `clang`, and MCP paths. `full` extracts the full profile. `apply` writes the project template without launching anything. `run` and `vscode` apply the template automatically.

## VS Code and MCP servers

Open `kilo.code-workspace` after `apply`, or use `kilo vscode`. In VS Code, open **Agent Behaviour -> MCP Servers**.

- `cbm` is enabled by default. It stores its index under `.kilo-cache/cbm` and its runtime locks under `.kilo-cache/cbm-rt`.
- `rea` is disabled by default to preserve the model context window. Enable it only for deep Ghidra/JDK 25 reverse engineering, then set `"enabled": false` again.
- On Windows, local `rea` Ghidra supports native PE and DOS MZ binaries. To decompile Linux/Android ELF (`.so`/`.o`) binaries, run `rea` on Linux or use hybrid mode (`kilo.cmd apply-hybrid` on Windows, `kilo hybrid` on Unix).
- Cold-start note: the first `binary_session` call can report `runtime_unavailable` while the 5 s Java probe warms up; retry once.
  Warm runs finish in under a second, and the 30000 ms MCP timeout covers the client handshake rather than the Java probe.

## Profiles

| Profile | Use case | Included |
|---|---|---|
| `core` | Embedded C/C++, code review, document conversion | `ripgrep`, `fd-find`, `cppcheck`, `poppler`, `pandoc`, Python 3.11, `pandas`, `openpyxl`, `python-docx`, `python-pptx`, `pyserial`, `markitdown` with `docx/pdf/pptx/xlsx` extras |
| `full` | Reverse engineering, decompilation, REA MCP | Everything in `core` plus Node.js 22, OpenJDK 25, `llvm-tools`, bundled `clang`, `binwalk` (Linux/macOS), Ghidra, and `rea-agents` |

The bundled `clang` supports `-fsyntax-only`, `-E`, and native or cross-target `-c`/`-S` output. The resulting `.o`/`.s` files can be inspected with `llvm-objdump` and Ghidra. On Windows, linking a full `.exe` is optional; `-c` is sufficient for isolated ABI and structure-offset checks.

## Release artifact sizes

Sizes are from the verified local build. Minor differences are expected between packaging tools.

| Artifact | Bytes | Size |
|---|---:|---:|
| `kilo-kit/packs/kilo-core-win-64.ps1` | 433,925,184 | 413.82 MiB |
| `kilo-kit/packs/kilo-core-linux-64.sh` | 331,211,053 | 315.87 MiB |
| `kilo-kit/packs/kilo-core-osx-arm64.sh` | 265,489,461 | 253.19 MiB |
| `kilo-kit/packs/kilo-full-win-64.ps1` | 1,444,892,396 | 1377.96 MiB (1.35 GiB) |
| `kilo-kit/packs/kilo-full-linux-64.sh` | 807,972,485 | 770.54 MiB |
| `kilo-kit/packs/kilo-full-osx-arm64.sh` | 669,060,833 | 638.07 MiB |
| `dist/kilo-kit-win-64.zip` | 2,253,568,817 | 2.10 GiB |
| `dist/kilo-kit-linux-64.zip` | 1,632,453,876 | 1.52 GiB |
| `dist/kilo-kit-osx-arm64.zip` | 1,520,949,851 | 1.42 GiB |
| `dist/kilo-kit-vendor-assets.zip` | 1,221,164,903 | 1.14 GiB |

## Project customization and cleanup

- **Global settings**: put personal MCP servers, provider keys, and user-wide preferences in `~/.config/kilo/kilo.jsonc` (Windows: `%USERPROFILE%\.config\kilo\kilo.jsonc`). Project `apply` does not overwrite global settings.
- **Custom rules**: add `.kilo/rules/<name>.md`. `apply` manages `embedded-core.md`, `re-tools.md`, and `isolated-env.md`, but preserves custom rule files.
- **IDA backend**: set `REA_IDA_MCP_CONFIG` to an absolute IDA MCP registration JSON in the `rea.environment` block, enable `rea` for the session, then disable it again.
- **Managed files**: `.kilo/kilo.jsonc`, `.kilo-cache/opencode.json`, `kilo.code-workspace`, and the managed rule files are overwritten by `apply`. Global settings and custom rule files are user-owned.
- **Cleanup**: run `kilo-tpl clean` (Unix) or `kilo-tpl.ps1 clean` (Windows), or use `kilo clean`. This removes generated project files and caches without touching global settings.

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

Before building, download `kilo-kit-vendor-assets.zip` from the GitHub Releases page and extract it to the repository root. This restores `kilo-kit/bin/` and `kilo-kit/opt/`, which are intentionally excluded from Git. Verify the archive:

```text
SHA256: 27d42ed8797175c973a1d8d8a1468e217c62fd2115161d2a7c831efd2f98c880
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

## License

The build scripts, launchers, and configuration templates in `kilo-builder` are licensed under the MIT License - see the [LICENSE](LICENSE) file for details. Third-party open-source binaries and packages bundled in `kilo-kit` remain governed by their respective upstream licenses as detailed in `kilo-kit/THIRD_PARTY_NOTICES.md`.
