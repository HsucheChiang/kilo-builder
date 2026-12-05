param(
    [ValidateSet("core", "full")]
    [string]$Profile = "core"
)

$ErrorActionPreference = "Stop"
$KitDir = $PSScriptRoot
$PackPs1 = Join-Path $KitDir "packs\kilo-$Profile-win-64.ps1"
$EnvDir = Join-Path $KitDir "env"
$ProfileFile = Join-Path $KitDir ".active-profile"

if (-not (Test-Path $PackPs1)) {
    Write-Error "[ERROR] Offline pack not found: $PackPs1"
    exit 1
}

function Find-AsciiMarker {
    param([System.IO.FileStream]$Fs, [long]$StartPos, [string]$Marker)
    $mLen = $Marker.Length
    $chunkSize = 4 * 1024 * 1024
    $buf = New-Object byte[] ($chunkSize + $mLen)
    $Fs.Position = $StartPos
    $overlap = 0
    while ($true) {
        $baseOffset = $Fs.Position - $overlap
        $read = $Fs.Read($buf, $overlap, $chunkSize)
        if ($read -le 0) { return -1L }
        $total = $overlap + $read
        $text = [System.Text.Encoding]::ASCII.GetString($buf, 0, $total)
        $idx = $text.IndexOf($Marker, [System.StringComparison]::Ordinal)
        if ($idx -ge 0) { return $baseOffset + $idx }
        if ($total -ge $mLen) {
            [Array]::Copy($buf, $total - $mLen, $buf, 0, $mLen)
            $overlap = $mLen
        } else {
            $overlap = $total
        }
    }
}

function Copy-Base64Range {
    param([System.IO.FileStream]$Fs, [long]$StartPos, [long]$EndPos, [string]$OutFile)
    $Fs.Position = $StartPos
    $remaining = $EndPos - $StartPos
    $buf = New-Object byte[] (4 * 1024 * 1024)
    $outStream = [System.IO.File]::Create($OutFile)
    $transform = [System.Security.Cryptography.FromBase64Transform]::new(
        [System.Security.Cryptography.FromBase64TransformMode]::IgnoreWhiteSpaces
    )
    $crypto = [System.Security.Cryptography.CryptoStream]::new(
        $outStream, $transform, [System.Security.Cryptography.CryptoStreamMode]::Write
    )
    try {
        while ($remaining -gt 0) {
            $toRead = [int][Math]::Min($buf.Length, $remaining)
            $read = $Fs.Read($buf, 0, $toRead)
            if ($read -le 0) { break }
            $crypto.Write($buf, 0, $read)
            $remaining -= $read
        }
        $crypto.FlushFinalBlock()
    }
    finally {
        $crypto.Dispose()
        $transform.Dispose()
        $outStream.Dispose()
    }
}

function Invoke-PixiPackStream {
    param([string]$PackFile, [string]$TargetDir)
    $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
    $archivePath = Join-Path $tmpDir "archive.tar"
    $unpackExe   = Join-Path $tmpDir "pixi-unpack.exe"

    $hdrMarker = "`n__END_HEADER__"
    $arcMarker = "`n__END_ARCHIVE__"

    $fs = [System.IO.File]::OpenRead($PackFile)
    try {
        $hdrPos = Find-AsciiMarker -Fs $fs -StartPos 0 -Marker $hdrMarker
        if ($hdrPos -lt 0) { throw "Marker __END_HEADER__ not found in $PackFile" }
        $arcStart = $hdrPos + $hdrMarker.Length

        $arcPos = Find-AsciiMarker -Fs $fs -StartPos $arcStart -Marker $arcMarker
        if ($arcPos -lt 0) { throw "Marker __END_ARCHIVE__ not found in $PackFile" }
        $exeStart = $arcPos + $arcMarker.Length

        Copy-Base64Range -Fs $fs -StartPos $arcStart -EndPos $arcPos -OutFile $archivePath
        Copy-Base64Range -Fs $fs -StartPos $exeStart -EndPos $fs.Length -OutFile $unpackExe
    }
    finally {
        $fs.Dispose()
    }

    Push-Location $TargetDir
    try {
        & $unpackExe $archivePath
        if ($LASTEXITCODE -ne 0) { throw "pixi-unpack failed with exit code $LASTEXITCODE" }
    }
    finally {
        Pop-Location
        Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
    }
}

$CurrentProfile = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "" }

if ((-not (Test-Path $EnvDir)) -or ($CurrentProfile -ne $Profile)) {
    if (Test-Path $EnvDir) {
        Write-Host "[win-64] Switching environment from '$CurrentProfile' to '$Profile'..."
        Remove-Item -Recurse -Force $EnvDir
    }
    Write-Host "[win-64] Extracting '$Profile' offline environment in-place (zero global modification)..." -ForegroundColor Cyan
    Invoke-PixiPackStream -PackFile $PackPs1 -TargetDir $KitDir
    Set-Content -Path $ProfileFile -Value $Profile -NoNewline
} else {
    Write-Host "[win-64] Profile '$Profile' is already initialized."
}

# On win-64, cppcheck resolves cfg/platforms relative to Library\bin, but the
# conda package keeps them under share\Cppcheck. Copy them idempotently after
# unpacking; use physical copies (no junctions or symlinks).
$CppcheckShare = Join-Path $EnvDir "share\Cppcheck"
$CppcheckBin = Join-Path $EnvDir "Library\bin"
if (Test-Path $CppcheckBin) {
    $CppcheckCfg = Join-Path $CppcheckShare "cfg"
    $CppcheckBinCfg = Join-Path $CppcheckBin "cfg"
    if ((Test-Path $CppcheckCfg) -and -not (Test-Path $CppcheckBinCfg)) {
        Copy-Item -Recurse -Force $CppcheckCfg $CppcheckBinCfg
    }
    $CppcheckPlatforms = Join-Path $CppcheckShare "platforms"
    $CppcheckBinPlatforms = Join-Path $CppcheckBin "platforms"
    if ((Test-Path $CppcheckPlatforms) -and -not (Test-Path $CppcheckBinPlatforms)) {
        Copy-Item -Recurse -Force $CppcheckPlatforms $CppcheckBinPlatforms
    }
}

Write-Host "[DONE] Active profile: $Profile" -ForegroundColor Green
Write-Host "       Navigate to your project and run the 'kilo' launcher (or: _internal\kilo-tpl.ps1 sync)"