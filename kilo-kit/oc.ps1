$ErrorActionPreference = "Stop"
$InternalDir = $PSScriptRoot
$ProfileFile = Join-Path $InternalDir ".active-profile"
$Profile = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "core" }

# Resolve the personal space, isolate native auth/state, import user\.env,
# and run an idempotent template sync before the CLI starts.
. (Join-Path $InternalDir "scripts\launch-env.ps1")

$ExtraPaths = @(
    "$InternalDir\bin\win-64",
    "$InternalDir\opt\jadx\bin",
    "$InternalDir\env",
    "$InternalDir\env\Scripts",
    "$InternalDir\env\Library\bin"
) -join ";"

$env:PATH = "$ExtraPaths;$env:PATH"
if ([string]::IsNullOrWhiteSpace($env:JADX_OPTS)) {
    $env:JADX_OPTS = "-Xmx4g"
}

# Point upstream opencode CLI to the project-specific cached config instead of a root opencode.json.
$ProjectOpencodeConfig = Join-Path (Get-Location).Path ".kilo-cache\opencode.json"
if (Test-Path $ProjectOpencodeConfig) {
    # CBM requires CBM_RUNTIME_DIR to exist before startup; recreate it if the user removed it.
    New-Item -ItemType Directory -Force -Path (Join-Path (Get-Location).Path ".kilo-cache\cbm-rt") | Out-Null
    $env:OPENCODE_CONFIG = $ProjectOpencodeConfig
}

if (($Profile -eq "full") -and (Test-Path "$InternalDir\opt\ghidra")) {
    $env:GHIDRA_INSTALL_DIR = "$InternalDir\opt\ghidra"
    # win-64 conda-forge JDK 25+ ships java.exe under Library\bin, so JAVA_HOME must be Library.
    if (Test-Path "$InternalDir\env\Library\bin\java.exe") {
        $env:JAVA_HOME = "$InternalDir\env\Library"
    } elseif (Test-Path "$InternalDir\env\Library\lib\jvm\bin\java.exe") {
        $env:JAVA_HOME = "$InternalDir\env\Library\lib\jvm"
    } else {
        $env:JAVA_HOME = "$InternalDir\env"
    }
}

& "$InternalDir\bin\win-64\opencode.exe" @args
exit $LASTEXITCODE