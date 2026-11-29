param(
    [Parameter(Position = 0)][string]$Cmd = "",
    [Parameter(Position = 1)][string]$Arg1 = "",
    [Parameter(Position = 2)][string]$Arg2 = "",
    [Parameter(Position = 3)][string]$Arg3 = "",
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$RemainingArgs = @()
)

$ErrorActionPreference = "Stop"
$InternalDir = $PSScriptRoot
$ProfileFile = Join-Path $InternalDir ".active-profile"
$EnvDir      = Join-Path $InternalDir "env"

# Personal space, native auth isolation, and user\.env import. The template
# sync runs after the profile is ensured, so skip the source-time sync here.
$KiloSkipSync = $true
. (Join-Path $InternalDir "scripts\launch-env.ps1")

function Ensure-Env([string]$prof) {
    $cur = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "" }
    if ((-not (Test-Path $EnvDir)) -or ($cur -ne $prof)) {
        & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "init.ps1") -Profile $prof
    }
}

$activeProf = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "core" }

switch ($Cmd.ToLower()) {
    "" {
        Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", (Join-Path $InternalDir "gui-launcher.ps1"))
    }
    "core"   { Ensure-Env "core"; Invoke-KiloSync }
    "full"   { Ensure-Env "full"; Invoke-KiloSync }
    "run"    {
        Ensure-Env $activeProf
        Invoke-KiloSync
        $RunArgs = @()
        if ($Arg1) { $RunArgs += $Arg1 }
        if ($Arg2) { $RunArgs += $Arg2 }
        if ($Arg3) { $RunArgs += $Arg3 }
        if ($RemainingArgs) { $RunArgs += $RemainingArgs }
        # The sync above already covered this project; tell oc.ps1 to skip its own.
        $env:KILO_SYNC_DONE = "1"
        & (Join-Path $InternalDir "oc.ps1") @RunArgs
    }
    "vscode" { Ensure-Env $activeProf; Invoke-KiloSync; Start-Process "kilo.code-workspace" }
    { $_ -eq "hybrid" -or $_ -eq "apply-hybrid" } {
        Ensure-Env $activeProf
        $HybridArgs = @("hybrid")
        if ($Arg1) { $HybridArgs += $Arg1 }
        if ($Arg2) { $HybridArgs += $Arg2 }
        & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") @HybridArgs
    }
    "clean"  { & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") clean; Remove-Item -Force -ErrorAction SilentlyContinue ".kilo-hybrid.env" }
    "doctor" {
        Write-Host "Active Profile : $(if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { 'not initialized' })"
        Write-Host "User Dir       : $env:KILO_USER_DIR"
        Write-Host "User Config    : $(Test-Path (Join-Path $env:KILO_USER_DIR 'config.json'))"
        Write-Host "User Env       : $(Test-Path (Join-Path $env:KILO_USER_DIR '.env'))"
        Write-Host "Hybrid Notes   : $(Test-Path (Join-Path (Get-Location).Path '.kilo-hybrid.md'))"
        Write-Host "Env Extracted  : $(Test-Path $EnvDir)"
        Write-Host "Remote cbm Bin : $(Test-Path (Join-Path $InternalDir 'remote-bin\codebase-memory-mcp'))"
        if ($activeProf -eq "full") {
            $clang = Join-Path $InternalDir "env\Library\bin\clang.exe"
            if (-not (Test-Path $clang)) { $clang = Join-Path $InternalDir "env\clang.exe" }
            Write-Host "Bundled clang  : $(if (Test-Path $clang) { $clang } else { 'MISSING' })"
        }
    }
    default  {
        Write-Host "Usage: kilo [ (no args: GUI) | run | vscode | hybrid [host] [path] | core | full | doctor | clean ]"
        exit 1
    }
}