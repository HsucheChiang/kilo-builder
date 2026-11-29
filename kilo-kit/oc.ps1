$ErrorActionPreference = "Stop"
$KitDir = $PSScriptRoot
$ProfileFile = Join-Path $KitDir ".active-profile"
$Profile = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "core" }

$StateDir = Join-Path $KitDir ".opencode-state"
foreach ($sub in @("config", "data", "cache", "state")) {
    New-Item -ItemType Directory -Force -Path (Join-Path $StateDir $sub) | Out-Null
}

$ExtraPaths = @(
    "$KitDir\bin\win-64",
    "$KitDir\env",
    "$KitDir\env\Scripts",
    "$KitDir\env\Library\bin"
) -join ";"

$env:PATH = "$ExtraPaths;$env:PATH"
$env:XDG_CONFIG_HOME = "$StateDir\config"
$env:XDG_DATA_HOME   = "$StateDir\data"
$env:XDG_CACHE_HOME  = "$StateDir\cache"
$env:XDG_STATE_HOME  = "$StateDir\state"

# Point upstream opencode CLI to the project-specific cached config instead of a root opencode.json.
$ProjectOpencodeConfig = Join-Path (Get-Location).Path ".kilo-cache\opencode.json"
if (Test-Path $ProjectOpencodeConfig) {
    # CBM requires CBM_RUNTIME_DIR to exist before startup; recreate it if the user removed it.
    New-Item -ItemType Directory -Force -Path (Join-Path (Get-Location).Path ".kilo-cache\cbm-rt") | Out-Null
    $env:OPENCODE_CONFIG = $ProjectOpencodeConfig
}

if (($Profile -eq "full") -and (Test-Path "$KitDir\opt\ghidra")) {
    $env:GHIDRA_INSTALL_DIR = "$KitDir\opt\ghidra"
    # win-64 conda-forge JDK 25+ ships java.exe under Library\bin, so JAVA_HOME must be Library.
    if (Test-Path "$KitDir\env\Library\bin\java.exe") {
        $env:JAVA_HOME = "$KitDir\env\Library"
    } elseif (Test-Path "$KitDir\env\Library\lib\jvm\bin\java.exe") {
        $env:JAVA_HOME = "$KitDir\env\Library\lib\jvm"
    } else {
        $env:JAVA_HOME = "$KitDir\env"
    }
}

& "$KitDir\bin\win-64\opencode.exe" @args
