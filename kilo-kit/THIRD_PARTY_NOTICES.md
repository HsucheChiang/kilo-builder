# Third-Party Notices

This distribution (`kilo-kit`) redistributes unmodified upstream open-source binaries and packages. The complete multi-platform package set and SPDX license identifiers are pinned in `licenses/pixi.lock`, and `licenses/pixi-packages-manifest.txt` provides a human-readable snapshot of the core environment. Full license texts, copyright notices, and upstream `NOTICE` files for every bundled component are included either in `licenses/`, within `opt/ghidra/licenses/`, or inside the `packs/` archives (extracted into `_internal/env/` upon initialization), in addition to being available from their upstream repositories.

## Standalone components

- **OpenCode** - MIT License. Copyright (c) the OpenCode authors and contributors. See `licenses/opencode-LICENSE.txt`.
- **Kilo Code CLI (`Kilo-Org/kilocode`, fork of OpenCode, v1.19.6)** - MIT License. Copyright (c) 2026 Kilo Code; Copyright (c) 2025 opencode. See `licenses/LICENSE-KILOCODE-CLI.txt`.
- **codebase-memory-mcp** - MIT License. Copyright (c) the codebase-memory-mcp authors and contributors. See `licenses/codebase-memory-mcp-LICENSE.txt` and `licenses/codebase-memory-mcp-THIRD_PARTY_NOTICES.md`.
- **Ghidra** - Apache License 2.0. Copyright (c) National Security Agency (NSA) and contributors. See `licenses/ghidra-LICENSE.txt` and `opt/ghidra/licenses/`. All upstream copyright and NOTICE files under `opt/ghidra/` are preserved unmodified.
- **jadx 1.5.7** - Apache License 2.0. Copyright (c) the jadx authors and contributors. No JRE is bundled; jadx runs on the JDK from the `full` profile. See `licenses/jadx-LICENSE.txt`, `licenses/jadx-NOTICE.txt`, and the unmodified `opt/jadx/LICENSE` and `opt/jadx/NOTICE` files.
- **REA (`rea-agents`)** - MIT License. Copyright (c) the REA project authors and contributors. See `licenses/rea-LICENSE.txt` and `licenses/rea-THIRD_PARTY_NOTICES.md`.

## Runtime and reverse-engineering toolchain

- **OpenJDK 25** (`openjdk` 25.0.5.1) - GPL-2.0-or-later WITH Classpath-exception-2.0. Copyright (c) Oracle and/or its affiliates, and OpenJDK contributors.
- **ripgrep** 16.0.0 - MIT License. Copyright (c) the ripgrep contributors.
- **fd-find** 10.5.2 - MIT License. Copyright (c) the fd contributors.
- **jq** 1.8.2 (Linux/macOS) - MIT License. Copyright (c) Stephen Dolan and the jq contributors.
- **gojq** 0.12.20 (Windows jq-compatible JSON processor) - MIT License. Copyright (c) itchyny.
- **ast-grep** 0.51.3 - MIT License. Copyright (c) the ast-grep contributors.
- **pyelftools** 0.33 - Unlicense. Copyright (c) the pyelftools contributors.
- **Capstone** 5.0.9 - BSD-3-Clause License. Copyright (c) the Capstone project contributors.
- **dtc / libfdt** 1.7.2 (Linux/macOS full profile) - GPL-2.0-or-later / BSD-2-Clause. Copyright (c) the device tree compiler contributors.
- **LLVM / Clang 23.1.6** (`clang`, `clang-23`, `clang_impl_*`, `llvm-tools`, `compiler-rt`, `libclang-cpp`, `llvm-openmp`) - Apache License 2.0 WITH LLVM-exception. Copyright (c) the LLVM Project contributors.
- **Apple cctools and ld64** (`cctools`, `ld64`, osx-arm64) - Apple Public Source License 2.0 (APSL-2.0). Copyright (c) Apple Inc.
- **Apple tapi** (`tapi`, osx-arm64) - NCSA License. Copyright (c) the tapi contributors.
- **libsigtool and sigtool-codesign** (osx-arm64) - MIT License. Copyright (c) the respective authors and contributors.

## Document conversion stack

- **markitdown** 0.1.9 - MIT License. Copyright (c) Microsoft Corporation.
- **markitdown extras and dependencies**:
  - `mammoth` - BSD-2-Clause License.
  - `pdfminer.six` - MIT License.
  - `pdfplumber` - MIT License.
  - `pypdfium2` - BSD-3-Clause and Apache-2.0; includes PDFium dependency licenses.
  - `python-docx` - MIT License.
  - `python-pptx` - MIT License.
  - `openpyxl` - MIT License.
  - `pandas` - BSD-3-Clause License.
  - `pyserial` - BSD-3-Clause License.
  - `cryptography` - Apache-2.0 OR BSD-3-Clause License.
  - `cffi` - MIT License.
  - `pycparser` - BSD-3-Clause License.
  - `cobble` - BSD-3-Clause License.
  Copyright (c) the respective authors and contributors.

## Other packages

- **Other conda-forge and PyPI packages**: The remaining packages in `licenses/pixi.lock` are distributed under the licenses recorded in that lockfile, including MIT, BSD-2-Clause, BSD-3-Clause, Apache-2.0, GPL-2.0/3.0, LGPL, MPL, and other OSI-approved licenses. Full license texts are bundled within the packaged archives. For any component licensed under GPL, LGPL, or APSL-2.0, corresponding machine-readable source code at the exact versions pinned in `licenses/pixi.lock` is available from the upstream repositories and conda-forge feedstocks, or upon written request via this project's repository for at least three (3) years from the date of distribution.

## Trademarks and Non-Endorsement

All third-party product names, logos, and brands (including OpenCode, Kilo Code, Ghidra, OpenJDK, LLVM/Clang, Microsoft MarkItDown, and Apple cctools) are property of their respective owners. Inclusion in this distribution does not imply endorsement by or affiliation with any upstream copyright holder.
