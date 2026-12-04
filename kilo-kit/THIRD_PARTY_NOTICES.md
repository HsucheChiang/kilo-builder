# Third-Party Notices

This distribution (`kilo-kit`) redistributes upstream binaries and packages, including open-source components and the necessary Microsoft Windows system runtime components (UCRT and the Visual C++ 2015-2022 runtime). Intel MKL is intentionally not included: the Windows environments use the BSD-3-Clause OpenBLAS implementation for BLAS and LAPACK.

License records and texts are provided in these locations:

- `licenses/pixi.lock` - the complete multi-platform conda package set with the license metadata recorded by the solver.
- `licenses/pypi-packages-manifest.txt` - the PyPI package names, versions, and licenses.
- `licenses/pixi-packages-manifest.txt` - a human-readable snapshot of the core environment.
- `licenses/` - component-specific license and notice texts, including the texts added for FreeType, SQLite, LIEF, markitdown, Magika, FlatBuffers, cobble, and the Microsoft runtimes.
- `opt/ghidra/licenses/` - the upstream Ghidra license directory.
- `packs/` - the `.conda` and `.whl` archives retain license and notice files where upstream packages provide them. Those archive license files are not extracted into `_internal/env/` during initialization. Component texts for packages whose archives omit a license file are supplied in `licenses/`.

## Standalone components

- **OpenCode CLI v2.4.3** - MIT License. Copyright (c) the OpenCode authors and contributors. See `licenses/opencode-LICENSE.txt`. The compiled binary embeds third-party dependencies; the complete dependency list and corresponding source are available from https://github.com/anomalyco/opencode.
- **Kilo Code CLI (`Kilo-Org/kilocode`, OpenCode-based distribution v2.4.3)** - MIT License. Copyright (c) 2026 Kilo Code; Copyright (c) 2025 opencode. See `licenses/LICENSE-KILOCODE-CLI.txt`. Bundled dependency information and source are available from https://github.com/Kilo-Org/kilocode.
- **codebase-memory-mcp 0.12.1** - MIT License. Copyright (c) the codebase-memory-mcp authors and contributors. See `licenses/codebase-memory-mcp-LICENSE.txt` and `licenses/codebase-memory-mcp-THIRD_PARTY_NOTICES.md`.
- **Ghidra** - Apache License 2.0. Copyright (c) National Security Agency (NSA) and contributors. See `licenses/ghidra-LICENSE.txt` and `opt/ghidra/licenses/`. All upstream copyright and NOTICE files under `opt/ghidra/` are preserved unmodified.
- **jadx 1.5.7** - Apache License 2.0. Copyright (c) the jadx authors and contributors. No JRE is bundled; jadx runs on the JDK from the `full` profile. See `licenses/jadx-LICENSE.txt`, `licenses/jadx-NOTICE.txt`, and the unmodified `opt/jadx/LICENSE` and `opt/jadx/NOTICE` files.
- **REA (`rea-agents`)** - MIT License. Copyright (c) the REA project authors and contributors. See `licenses/rea-LICENSE.txt` and `licenses/rea-THIRD_PARTY_NOTICES.md`.

## Microsoft Windows system runtime

- **Microsoft UCRT** (`ucrt` 10.0.26100.0) - Microsoft Windows SDK license terms. See `licenses/microsoft-ucrt-LICENSE.txt`.
- **Microsoft Visual C++ 2015-2022 runtime** (`vc14_runtime` 14.52.37029 and the `vs2015_runtime` wrapper) - Microsoft Visual C++ Redistributable license terms. See `licenses/microsoft-vcpp-runtime-LICENSE.txt`.

## Runtime and reverse-engineering toolchain

- **OpenJDK 25** (`openjdk` 25.0.5.1) - GPL-2.0-or-later WITH Classpath-exception-2.0. Copyright (c) Oracle and/or its affiliates, and OpenJDK contributors.
- **ripgrep** 16.0.0 - MIT License. Copyright (c) the ripgrep contributors.
- **fd-find** 10.5.2 - MIT License. Copyright (c) the fd contributors.
- **jq** 1.8.2 (Linux/macOS) - MIT License. Copyright (c) Stephen Dolan and the jq contributors.
- **gojq** 0.12.20 (Windows jq-compatible JSON processor) - MIT License. Copyright (c) itchyny.
- **ast-grep** 0.51.3 - MIT License. Copyright (c) the ast-grep contributors.
- **pyelftools** 0.33 - Unlicense. Copyright (c) the pyelftools contributors.
- **construct** 2.10.70 (PyPI) - MIT License. Copyright (c) the Construct contributors.
- **Capstone** 5.0.9 - BSD-3-Clause License. Copyright (c) the Capstone project contributors.
- **LIEF** 1.0.0 - Apache License 2.0. Copyright (c) Romain Thomas and the LIEF contributors. See `licenses/lief-LICENSE.txt`.
- **binwalk** 3.1.0 - MIT License. Copyright (c) the binwalk contributors.
- **dtc / libfdt** 1.7.2 (Linux/macOS full profile) - GPL-2.0-or-later / BSD-2-Clause. Copyright (c) the device tree compiler contributors.
- **OpenBLAS** 0.3.34 (Windows BLAS/LAPACK) - BSD-3-Clause License. Copyright (c) the OpenBLAS contributors.
- **LLVM / Clang 23.1.6 and LLDB 22.1.8** (`clang`, `clang-23`, `clang_impl_*`, `clang-tools`, `clang-format`, `clang-format-23`, `clang-scan-deps`, `libclang13`, `llvm-tools`, `lldb`, `libclang-cpp22.1`, `libllvm22`, `compiler-rt`, `libclang-cpp`, `llvm-openmp`) - Apache License 2.0 WITH LLVM-exception. Copyright (c) the LLVM Project contributors.
- **Apple cctools and ld64** (`cctools`, `ld64`, osx-arm64) - Apple Public Source License 2.0 (APSL-2.0). Copyright (c) Apple Inc.
- **Apple tapi** (`tapi`, osx-arm64) - NCSA License. Copyright (c) the tapi contributors.
- **libsigtool and sigtool-codesign** (osx-arm64) - MIT License. Copyright (c) the respective authors and contributors.
- **Node.js** 22.x - MIT License. Copyright (c) the Node.js contributors.
- **Python** 3.11 - Python-2.0 License. Copyright (c) the Python Software Foundation.
- **pandoc** 3.14 - GPL-2.0-or-later. Copyright (c) John MacFarlane and contributors.
- **Poppler** 26.11.0 - GPL-2.0-or-later. Copyright (c) the Poppler contributors.
- **cppcheck** 2.22.0 - GPL-3.0-or-later. Copyright (c) the cppcheck contributors.
- **ccache** 4.14.3 - GPL-3.0-only. Copyright (c) the ccache contributors.

## Build, compression, and binary-analysis tools

- **Zig** 0.17.1 (win-64, linux-64) / 0.15.2 (osx-arm64 full profile) (`zig`, `zig_impl_*`, `zig_*`) - MIT License for the Zig compiler. The conda-forge archive also embeds components under Apache-2.0 WITH LLVM-exception, Apache-2.0, LGPL-2.1-or-later, BSD-2-Clause, BSD-3-Clause, ZPL-2.1, and Public Domain; see `licenses/pixi.lock`.
- **CMake** 4.5.1 - BSD-3-Clause License. Copyright (c) Kitware, Inc. and contributors.
- **Ninja** 1.13.2 - Apache License 2.0. Copyright (c) the Ninja contributors.
- **Zstandard (zstd)** 1.6.0 (win-64, linux-64) / 1.5.7 (osx-arm64 full profile) - BSD-3-Clause License. Copyright (c) Meta Platforms, Inc. and the zstd contributors.
- **LZ4** 4.4.5 (`lz4`) and 1.11.1 (`lz4-c`) - BSD-3-Clause License for the Python bindings/CLI package; the underlying `lz4-c` library is BSD-2-Clause. Copyright (c) Yann Collet and the LZ4 contributors.
- **yara-python** 4.5.2 - Apache License 2.0 for the Python bindings (wheel metadata); the bundled YARA engine is BSD-3-Clause. Copyright (c) VirusTotal and the YARA contributors.

## Fonts and special licenses

- **font-ttf-ubuntu** 0.83 - Ubuntu Font License 1.0.
- **font-ttf-inconsolata** 3.000 - SIL Open Font License 1.1.
- **font-ttf-source-code-pro** 2.038 - SIL Open Font License 1.1.
- **font-ttf-dejavu-sans-mono** 2.37 - BSD-3-Clause.
- **NSS** 3.118 and **NSPR** 4.41 - Mozilla Public License 2.0.
- **certifi** 2026.11.20 (PyPI) - Mozilla Public License 2.0.
- **libfreetype / libfreetype6** 2.14.3 - GPL-2.0-only OR FreeType License (FTL). The FTL text is in `licenses/freetype-LICENSE.txt`.
- **SQLite** 3.54.1 - Public Domain. See `licenses/libsqlite-blessing.txt`.
- **libcups** - Apache License 2.0.
- **libglvnd** - `LicenseRef-libglvnd` (MIT-style license).
- **libev** 4.33 - BSD-2-Clause OR GPL-2.0-or-later.

## Document conversion stack

- **markitdown** 0.1.9 - MIT License. Copyright (c) Microsoft Corporation. See `licenses/markitdown-LICENSE.txt`.
- **Magika** (`magika` 1.0.3) - Apache License 2.0. Copyright (c) Google LLC. See `licenses/magika-LICENSE.txt`.
- **FlatBuffers** 25.12.19 - Apache License 2.0. Copyright (c) Google LLC. See `licenses/flatbuffers-LICENSE.txt`.
- **cobble** 0.1.4 - BSD-3-Clause License. Copyright (c) Michael Williamson. See `licenses/cobble-LICENSE.txt`.
- **markitdown extras and dependencies**:
  - `mammoth` - BSD-2-Clause License.
  - `pdfminer.six` - MIT License.
  - `pdfplumber` - MIT License.
  - `pypdfium2` - BSD-3-Clause OR Apache-2.0; includes PDFium dependency licenses.
  - `python-docx` - MIT License.
  - `python-pptx` - MIT License.
  - `openpyxl` - MIT License.
  - `pandas` - BSD-3-Clause License.
  - `pyserial` - BSD-3-Clause License.
  - `cryptography` - Apache-2.0 OR BSD-3-Clause License.
  - `cffi` - MIT-0 License.
  - `pycparser` - BSD-3-Clause License.
  - `cobble` - BSD-3-Clause License.
  Copyright (c) the respective authors and contributors.

## Other packages

- **Conda packages**: the remaining conda packages are distributed under the licenses recorded for them in `licenses/pixi.lock`, including MIT, BSD-2-Clause, BSD-3-Clause, Apache-2.0, GPL-2.0/3.0, LGPL, MPL, and other terms. Their `.conda` archives in `packs/` retain upstream license and notice files where present.
- **PyPI packages**: the PyPI license records are in `licenses/pypi-packages-manifest.txt`; full texts are in the corresponding wheels under `packs/` where upstream provides them, and in `licenses/` for the components listed above.
- For GPL, LGPL, MPL, APSL, and FTL components, the exact versions and source offers are documented in `SOURCE_OFFER.md` and `licenses/pixi.lock`.

## Source code availability

See `SOURCE_OFFER.md` for the written offer, the complete list of GPL/LGPL/MPL/APSL/FTL packages, conda-forge feedstock URLs, and upstream source repositories.

## Trademarks and Non-Endorsement

All third-party product names, logos, and brands (including OpenCode, Kilo Code, Ghidra, OpenJDK, LLVM/Clang, Microsoft MarkItDown, and Apple cctools) are property of their respective owners. Inclusion in this distribution does not imply endorsement by or affiliation with any upstream copyright holder.
