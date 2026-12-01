# Shared Windows launch environment for kilo-kit startup scripts.
# Dot-source from oc.ps1, kilo-cli.ps1, or gui-launcher.ps1. It resolves the
# single personal space, isolates native auth/state under <user_dir>\data\,
# imports <user_dir>\.env with host environment winning, and runs an
# idempotent template sync.

$KiloInternal = Split-Path -Parent $PSScriptRoot
if ((Split-Path -Leaf $KiloInternal) -eq "_internal") {
    $KiloKitBase = Split-Path -Parent $KiloInternal
} else {
    $KiloKitBase = $KiloInternal
}

if ([string]::IsNullOrWhiteSpace($env:KILO_USER_DIR)) {
    $env:KILO_USER_DIR = Join-Path $KiloKitBase "user"
}
$KiloDataDir = Join-Path $env:KILO_USER_DIR "data"

if (Test-Path -LiteralPath (Join-Path $KiloInternal "opt\jadx\bin")) {
    $env:PATH = "$KiloInternal\opt\jadx\bin;$env:PATH"
}
if ([string]::IsNullOrWhiteSpace($env:JADX_OPTS)) {
    $env:JADX_OPTS = "-Xmx4g"
}

$env:XDG_DATA_HOME   = $KiloDataDir
$env:XDG_CONFIG_HOME = Join-Path $KiloDataDir "config"
$env:XDG_CACHE_HOME  = Join-Path $KiloDataDir "cache"
$env:XDG_STATE_HOME  = Join-Path $KiloDataDir "state"
foreach ($sub in @($env:XDG_DATA_HOME, $env:XDG_CONFIG_HOME, $env:XDG_CACHE_HOME, $env:XDG_STATE_HOME)) {
    New-Item -ItemType Directory -Force -Path $sub | Out-Null
}

function Import-KiloEnvFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        # Strip a UTF-8 BOM (Notepad / PowerShell 5.1 may write one) so the
        # first variable name is not polluted.
        $text = $line.TrimStart([char]0xFEFF).Trim()
        if (-not $text -or $text.StartsWith("#")) { continue }
        $index = $text.IndexOf("=")
        if ($index -le 0) { continue }
        $key = $text.Substring(0, $index).Trim()
        $value = $text.Substring($index + 1).Trim()
        if ($key -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { continue }
        if (($value.Length -ge 2) -and (
            (($value.StartsWith('"')) -and ($value.EndsWith('"'))) -or
            (($value.StartsWith("'")) -and ($value.EndsWith("'")))
        )) {
            $value = $value.Substring(1, $value.Length - 2)
        }
        if (-not (Test-Path -LiteralPath "Env:$key")) {
            Set-Item -Path "Env:$key" -Value $value
        }
    }
}

function Invoke-KiloSync {
    $script = Join-Path $KiloInternal "scripts\tpl_core.py"
    if (-not (Test-Path -LiteralPath $script)) { return }
    $python = Join-Path $KiloInternal "env\python.exe"
    $pythonArgs = @()
    if (-not (Test-Path -LiteralPath $python)) {
        if (Get-Command python -ErrorAction SilentlyContinue) {
            $python = "python"
        } elseif (Get-Command py -ErrorAction SilentlyContinue) {
            $python = "py"
            $pythonArgs = @("-3")
        } else {
            return
        }
    }
    $output = & $python @pythonArgs $script sync 2>&1
    if (($LASTEXITCODE -ne 0) -and $output) {
        Write-Host ($output -join "`n") -ForegroundColor Yellow
    }
}

Import-KiloEnvFile (Join-Path $env:KILO_USER_DIR ".env")

$LegacyEnv = Join-Path (Get-Location).Path ".kilo-hybrid.env"
if (Test-Path -LiteralPath $LegacyEnv) {
    Write-Host "[kilo] legacy .kilo-hybrid.env is still loaded for compatibility; migrate to $env:KILO_USER_DIR\.env plus .kilo-hybrid.md." -ForegroundColor DarkYellow
    Import-KiloEnvFile $LegacyEnv
}

# Launchers that only need the isolated environment set $KiloSkipSync first.
# A parent launcher that already synced sets $KiloSyncDone (in-process) or
# KILO_SYNC_DONE=1 (cross-process) so a nested script does not sync twice.
if (-not $KiloSkipSync -and -not $KiloSyncDone -and ($env:KILO_SYNC_DONE -ne "1")) {
    Invoke-KiloSync
    $KiloSyncDone = $true
}