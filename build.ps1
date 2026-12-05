$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
[Environment]::CurrentDirectory = $BaseDir
$LauncherDir = Join-Path $BaseDir "kilo-kit\launcher"

if (-not (Test-Path (Join-Path $LauncherDir "Start-Kilo.vbs"))) {
    throw "Launcher files missing in $LauncherDir"
}

if ((-not (Test-Path (Join-Path $BaseDir "kilo-kit\bin"))) -or (-not (Test-Path (Join-Path $BaseDir "kilo-kit\opt")))) {
    throw "Missing kilo-kit/bin or kilo-kit/opt. Download kilo-kit-vendor-assets.zip from the GitHub Releases page, extract it to the repository root, verify its SHA256 against the SHA256SUMS.txt file attached to the GitHub Release, and rerun build.ps1."
}

# All release zips carry POSIX 0755 modes. Windows tar.exe writes 0666 for Unix
# entries, so use Python's zipfile to set create_system=3 and external_attr.
$PythonExe = $null
$PythonArgs = @()
foreach ($candidate in @("python", "python3")) {
    $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
    if ($null -ne $cmd) {
        & $cmd.Source --version *> $null
        if ($LASTEXITCODE -eq 0) {
            $PythonExe = $cmd.Source
            break
        }
    }
}
if ($null -eq $PythonExe) {
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($null -ne $py) {
        & $py.Source -3 --version *> $null
        if ($LASTEXITCODE -eq 0) {
            $PythonExe = $py.Source
            $PythonArgs = @("-3")
        }
    }
}
if ($null -eq $PythonExe) {
    throw "Python 3 is required to build release zips with POSIX permissions. Install Python 3 and ensure 'python', 'python3', or 'py' is on PATH."
}

& $PythonExe @PythonArgs "$BaseDir\scripts\verify_licenses.py"
if ($LASTEXITCODE -ne 0) {
    throw "License verification failed; refusing to build release archives."
}

$PosixZipScript = Join-Path $env:TEMP "kilo-build-posix-zip.py"
$PosixZipSource = @'
import os
import shutil
import sys
import time
import zipfile

src, dst, platform = sys.argv[1], sys.argv[2], sys.argv[3]
prefix = "kilo-kit"

def is_executable(rel):
    if rel == "kilo" or rel == "Start-Kilo.command":
        return True
    if rel in ("_internal/init.sh", "_internal/kilo-tpl", "_internal/oc"):
        return True
    if rel.startswith("_internal/bin/" + platform + "/"):
        return True
    if rel.startswith("_internal/remote-bin/"):
        return True
    if rel == "_internal/opt/ghidra/support/analyzeHeadless":
        return True
    if rel in ("_internal/opt/jadx/bin/jadx", "_internal/opt/jadx/bin/jadx-gui"):
        return True
    if "/support/" in rel and os.path.splitext(rel)[1] == "":
        return True
    if rel.endswith(".sh") or rel.endswith("/ghidraRun"):
        return True
    if "/os/linux_x86_64/" in rel or "/os/mac_arm_64/" in rel:
        return True
    return False

def add_dir(archive, rel):
    arc = prefix + "/" + rel + "/" if rel else prefix + "/"
    info = zipfile.ZipInfo(arc)
    info.create_system = 3
    info.external_attr = (0o40755 << 16) | 0x10
    if rel:
        full = os.path.join(src, rel.replace("/", os.sep))
        info.date_time = time.localtime(os.path.getmtime(full))[:6]
    else:
        info.date_time = time.localtime()[:6]
    info.compress_type = zipfile.ZIP_STORED
    archive.writestr(info, b"")

with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as archive:
    add_dir(archive, "")
    for root, dirs, files in os.walk(src):
        dirs.sort()
        files.sort()
        # Never package the personal space (keys, OAuth caches, custom config).
        dirs[:] = [d for d in dirs if d != "user"]
        rel_root = os.path.relpath(root, src)
        rel_root = "" if rel_root == "." else rel_root.replace(os.sep, "/")
        for name in dirs:
            add_dir(archive, (rel_root + "/" + name) if rel_root else name)
        for name in files:
            rel = (rel_root + "/" + name) if rel_root else name
            full = os.path.join(root, name)
            info = zipfile.ZipInfo.from_file(full, prefix + "/" + rel)
            info.create_system = 3
            mode = 0o755 if is_executable(rel) else 0o644
            info.external_attr = (0o100000 | mode) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(full, "rb") as source, archive.open(info, "w") as target:
                shutil.copyfileobj(source, target, 1024 * 1024)
'@
[System.IO.File]::WriteAllText($PosixZipScript, $PosixZipSource, (New-Object System.Text.UTF8Encoding $false))

New-Item -ItemType Directory -Force -Path (Join-Path $BaseDir "dist") | Out-Null

foreach ($plat in @(
    @{ name = "linux-64";  ext = "sh"  },
    @{ name = "osx-arm64"; ext = "sh"  },
    @{ name = "win-64";    ext = "ps1" }
)) {
    $p = $plat.name
    $ext = $plat.ext
    $stageParent = Join-Path $BaseDir "dist\stage-$p"
    $rootStage   = Join-Path $stageParent "kilo-kit"
    $intStage    = Join-Path $rootStage "_internal"

    Remove-Item -Recurse -Force $stageParent -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path "$intStage\bin\$p", "$intStage\packs", "$intStage\opt" | Out-Null

    Copy-Item -Force "$LauncherDir\README.txt" "$rootStage\"
    Copy-Item -Force "$BaseDir\kilo-kit\.cbmignore" "$rootStage\"
    if ($p -eq "win-64") {
        Copy-Item -Force "$LauncherDir\Start-Kilo.vbs", "$LauncherDir\kilo.cmd" "$rootStage\"
        Copy-Item -Force "$LauncherDir\gui-launcher.ps1", "$LauncherDir\kilo-cli.ps1" "$intStage\"
    } elseif ($p -eq "osx-arm64") {
        Copy-Item -Force "$LauncherDir\kilo", "$LauncherDir\Start-Kilo.command" "$rootStage\"
    } else {
        Copy-Item -Force "$LauncherDir\kilo" "$rootStage\"
    }

    Copy-Item -Force "$BaseDir\kilo-kit\*.sh", "$BaseDir\kilo-kit\*.ps1", "$BaseDir\kilo-kit\kilo-tpl", "$BaseDir\kilo-kit\oc", "$BaseDir\kilo-kit\THIRD_PARTY_NOTICES.md", "$BaseDir\kilo-kit\SOURCE_OFFER.md" "$intStage\"
    Copy-Item -Recurse -Force "$BaseDir\kilo-kit\scripts" "$intStage\scripts"
    Remove-Item -Recurse -Force "$intStage\scripts\__pycache__" -ErrorAction SilentlyContinue
    Copy-Item -Recurse -Force "$BaseDir\kilo-kit\licenses", "$BaseDir\kilo-kit\rules" "$intStage\"
    Copy-Item -Recurse -Force "$BaseDir\kilo-kit\templates" "$rootStage\templates"
    # The personal space is never staged or packaged.
    Remove-Item -Recurse -Force "$rootStage\user", "$intStage\user" -ErrorAction SilentlyContinue
    Copy-Item -Force "$BaseDir\kilo-kit\bin\$p\*" "$intStage\bin\$p\"
    Copy-Item -Force "$BaseDir\kilo-kit\packs\kilo-*-$p.$ext" "$intStage\packs\"

    $linuxCbm = Join-Path $BaseDir "kilo-kit\bin\linux-64\codebase-memory-mcp"
    if (($p -ne "linux-64") -and (Test-Path $linuxCbm)) {
        New-Item -ItemType Directory -Force -Path "$intStage\remote-bin" | Out-Null
        Copy-Item -Force $linuxCbm "$intStage\remote-bin\"
    }

    if (Test-Path "$BaseDir\kilo-kit\opt\ghidra") { Copy-Item -Recurse -Force "$BaseDir\kilo-kit\opt\ghidra" "$intStage\opt\ghidra" }
    if (Test-Path "$BaseDir\kilo-kit\opt\jadx") { Copy-Item -Recurse -Force "$BaseDir\kilo-kit\opt\jadx" "$intStage\opt\jadx" }
    if (Test-Path "$BaseDir\kilo-kit\opt\rea-$p") {
        Copy-Item -Recurse -Force "$BaseDir\kilo-kit\opt\rea-$p" "$intStage\opt\rea"
        Get-ChildItem "$intStage\opt\rea" -Recurse -Force -Filter ".bin" | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }

    $zipOut = Join-Path $BaseDir "dist\kilo-kit-$p.zip"
    Remove-Item -Force $zipOut -ErrorAction SilentlyContinue
    & $PythonExe @PythonArgs $PosixZipScript $rootStage $zipOut $p
    if ($LASTEXITCODE -ne 0) { throw "ZIP creation failed for $p" }
    Remove-Item -Recurse -Force $stageParent
}

Remove-Item -Force $PosixZipScript -ErrorAction SilentlyContinue

& $PythonExe @PythonArgs "$BaseDir\scripts\write_sha256sums.py" (Join-Path $BaseDir "dist")
if ($LASTEXITCODE -ne 0) { throw "SHA256SUMS generation failed" }

Write-Host "`n=== Release Archives ===" -ForegroundColor Green
Get-ChildItem (Join-Path $BaseDir "dist\*.zip") | Select-Object Name, @{Name="Size(GB)";Expression={[math]::Round($_.Length / 1GB, 2)}}