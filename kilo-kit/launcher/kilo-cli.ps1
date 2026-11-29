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
    "core"   { Ensure-Env "core" }
    "full"   { Ensure-Env "full" }
    "run"    {
        Ensure-Env $activeProf
        if (-not (Test-Path ".kilo-hybrid.env")) {
            & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") apply
        }
        $RunArgs = @()
        if ($Arg1) { $RunArgs += $Arg1 }
        if ($Arg2) { $RunArgs += $Arg2 }
        if ($Arg3) { $RunArgs += $Arg3 }
        if ($RemainingArgs) { $RunArgs += $RemainingArgs }
        & (Join-Path $InternalDir "oc.ps1") @RunArgs
    }
    "vscode" { Ensure-Env $activeProf; if (-not (Test-Path ".kilo-hybrid.env")) { & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") apply }; Start-Process "kilo.code-workspace" }
    { $_ -eq "hybrid" -or $_ -eq "apply-hybrid" } {
        if (-not $Arg1 -or -not $Arg2 -or -not $Arg3) {
            Write-Error "Usage: kilo apply-hybrid <ssh-host> <remote-project> <remote-kit>"
            exit 1
        }
        Ensure-Env $activeProf
        [IO.File]::WriteAllText((Join-Path (Get-Location).Path ".kilo-hybrid.env"), "SSH_HOST=$Arg1`nREMOTE_PATH=$Arg2`nREMOTE_KIT=$Arg3`n", [Text.UTF8Encoding]::new($false))
        & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") apply-hybrid $Arg1 $Arg2 $Arg3
    }
    "clean"  { & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") clean; Remove-Item -Force -ErrorAction SilentlyContinue ".kilo-hybrid.env" }
    "doctor" {
        Write-Host "Active Profile : $(if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { 'not initialized' })"
        Write-Host "Env Extracted  : $(Test-Path $EnvDir)"
        Write-Host "Remote cbm Bin : $(Test-Path (Join-Path $InternalDir 'remote-bin\codebase-memory-mcp'))"
        if ($activeProf -eq "full") {
            $clang = Join-Path $InternalDir "env\Library\bin\clang.exe"
            if (-not (Test-Path $clang)) { $clang = Join-Path $InternalDir "env\clang.exe" }
            Write-Host "Bundled clang  : $(if (Test-Path $clang) { $clang } else { 'MISSING' })"
        }
    }
    default  {
        Write-Host "Usage: kilo [ (no args: GUI) | run | vscode | apply-hybrid <host> <remote-project> <remote-kit> | core | full | doctor | clean ]"
        exit 1
    }
}