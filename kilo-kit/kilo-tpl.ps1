param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet("apply", "apply-hybrid", "clean")]
    [string]$Action,

    [Parameter(Position = 1)]
    [string]$SshHost = "",

    [Parameter(Position = 2)]
    [string]$RemotePath = "",

    [Parameter(Position = 3)]
    [string]$RemoteKit = ""
)

$ErrorActionPreference = "Stop"
$KitDir = $PSScriptRoot
$ProfileFile = Join-Path $KitDir ".active-profile"
$Profile = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "core" }

$ProjDir = (Get-Location).Path
$KitJson = $KitDir.Replace('\', '\\')
$ProjJson = $ProjDir.Replace('\', '\\')
$CbmExe = "$KitJson\\bin\\win-64\\codebase-memory-mcp.exe"

$ExcludeFile = Join-Path $ProjDir ".git\info\exclude"
$Marker = "# >>> kilo-tpl >>>"
$EndMarker = "# <<< kilo-tpl <<<"
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false

function Write-Utf8NoBom {
    param([string]$RelPath, [string]$Content)
    $FullPath = Join-Path $ProjDir $RelPath
    $Parent = Split-Path -Parent $FullPath
    if ($Parent -and -not (Test-Path $Parent)) { New-Item -ItemType Directory -Force -Path $Parent | Out-Null }
    [System.IO.File]::WriteAllText($FullPath, ($Content -replace "`r`n", "`n"), $Utf8NoBom)
}

if ($Action -eq "apply" -or $Action -eq "apply-hybrid") {
    if ($Action -eq "apply-hybrid" -and ([string]::IsNullOrWhiteSpace($SshHost) -or [string]::IsNullOrWhiteSpace($RemotePath) -or [string]::IsNullOrWhiteSpace($RemoteKit))) {
        Write-Error "Usage: kilo-tpl.ps1 apply-hybrid <ssh-host> <remote-path> <remote-kit>"
        exit 1
    }
    if ($Action -eq "apply-hybrid") {
        $RemotePath = $RemotePath.TrimEnd([char[]]@('\', '/'))
        $RemoteKit = $RemoteKit.TrimEnd([char[]]@('\', '/'))
    }

    $ExtraVscEnv = ""
    $ExtraWsSettings = ""
    $ReaKiloJsonc = ""
    $ReaOpencodeJson = ""
    $ReaEntryFs = Join-Path $KitDir "opt\rea\node_modules\rea-agents\scripts\rea.mjs"

    # CBM requires CBM_RUNTIME_DIR to exist before startup; keep all cbm state project-local.
    New-Item -ItemType Directory -Force -Path (Join-Path $ProjDir ".kilo-cache\cbm"), (Join-Path $ProjDir ".kilo-cache\cbm-rt"), (Join-Path $ProjDir ".kilo-cache\cfg") | Out-Null

    if ($Profile -eq "full") {
        # On win-64 conda-forge, JDK 25+ ships java.exe under Library\bin, so JAVA_HOME must be Library.
        $JavaHomeDir = if (Test-Path "$KitDir\env\Library\bin\java.exe") {
            "$KitJson\\env\\Library"
        } elseif (Test-Path "$KitDir\env\Library\lib\jvm\bin\java.exe") {
            "$KitJson\\env\\Library\\lib\\jvm"
        } else {
            "$KitJson\\env"
        }
        $NodeExe = if (Test-Path "$KitDir\env\node.exe") { "$KitJson\\env\\node.exe" } else { "$KitJson\\env\\Library\\bin\\node.exe" }

        if (Test-Path "$KitDir\opt\ghidra") {
            $ExtraVscEnv = ",`n            `"GHIDRA_INSTALL_DIR`": `"$KitJson\\opt\\ghidra`",`n            `"JAVA_HOME`": `"$JavaHomeDir`""
        }
        if (Test-Path $ReaEntryFs) {
            $ReaEntryJson = "$KitJson\\opt\\rea\\node_modules\\rea-agents\\scripts\\rea.mjs"
            $ReaKiloJsonc = @"
,
        "rea": {
            "type": "local",
            "command": ["$NodeExe", "$ReaEntryJson", "mcp"],
            "enabled": false,
            "timeout": 30000,
            "environment": {
                "GHIDRA_INSTALL_DIR": "$KitJson\\opt\\ghidra",
                "JAVA_HOME": "$JavaHomeDir"
            }
        }
"@
            $ReaOpencodeJson = @"
,
        "rea": {
            "type": "local",
            "command": ["$NodeExe", "$ReaEntryJson", "mcp"],
            "enabled": false,
            "timeout": 30000,
            "environment": {
                "GHIDRA_INSTALL_DIR": "$KitJson\\opt\\ghidra",
                "JAVA_HOME": "$JavaHomeDir"
            }
        }
"@
        }
    }

    if ($Action -eq "apply-hybrid") {
        $FoldersJson = @"
[
        { "name": "Local (Board & Docs)", "path": "." },
        { "name": "Remote ($SshHost)", "uri": "remote-bridge://$SshHost$RemotePath" }
    ]
"@
        $ExtraWsSettings = ",`n        `"search.useRipgrep`": false"
        $CbmRemote = "mkdir -p '$RemotePath/.kilo-cache/cbm' '$RemotePath/.kilo-cache/cbm-rt' '$RemotePath/.kilo-cache/cfg' && CBM_CACHE_DIR='$RemotePath/.kilo-cache/cbm' CBM_RUNTIME_DIR='$RemotePath/.kilo-cache/cbm-rt' XDG_CONFIG_HOME='$RemotePath/.kilo-cache/cfg' '$RemoteKit/_internal/bin/linux-64/codebase-memory-mcp'"
        $ReaRemote = "GHIDRA_INSTALL_DIR='$RemoteKit/_internal/opt/ghidra' JAVA_HOME='$RemoteKit/_internal/env/lib/jvm' '$RemoteKit/_internal/env/bin/node' '$RemoteKit/_internal/opt/rea/node_modules/rea-agents/scripts/rea.mjs' mcp"
        $CbmKiloJsonc = @"
"cbm": {
            "type": "local",
            "command": ["ssh", "$SshHost", "$CbmRemote"],
            "enabled": true
        }
"@
        $CbmOpencodeJson = @"
"cbm": {
            "type": "local",
            "command": ["ssh", "$SshHost", "$CbmRemote"],
            "enabled": true
        }
"@
        if ($Profile -eq "full") {
            $ReaKiloJsonc = @"
,
        "rea": {
            "type": "local",
            "command": ["ssh", "$SshHost", "$ReaRemote"],
            "enabled": false,
            "timeout": 30000
        }
"@
            $ReaOpencodeJson = @"
,
        "rea": {
            "type": "local",
            "command": ["ssh", "$SshHost", "$ReaRemote"],
            "enabled": false,
            "timeout": 30000
        }
"@
        }
    } else {
        $FoldersJson = '[{ "path": "." }]'
        $CbmKiloJsonc = @"
"cbm": {
            "type": "local",
            "command": ["$CbmExe"],
            "enabled": true,
            "environment": {
                "CBM_CACHE_DIR": "$ProjJson\\.kilo-cache\\cbm",
                "CBM_RUNTIME_DIR": "$ProjJson\\.kilo-cache\\cbm-rt",
                "XDG_CONFIG_HOME": "$ProjJson\\.kilo-cache\\cfg",
                "XDG_CACHE_HOME": "$ProjJson\\.kilo-cache\\cache",
                "XDG_DATA_HOME": "$ProjJson\\.kilo-cache\\data"
            }
        }
"@
        $CbmOpencodeJson = @"
"cbm": {
            "type": "local",
            "command": ["$CbmExe"],
            "enabled": true,
            "environment": {
                "CBM_CACHE_DIR": "$ProjJson\\.kilo-cache\\cbm",
                "CBM_RUNTIME_DIR": "$ProjJson\\.kilo-cache\\cbm-rt",
                "XDG_CONFIG_HOME": "$ProjJson\\.kilo-cache\\cfg",
                "XDG_CACHE_HOME": "$ProjJson\\.kilo-cache\\cache",
                "XDG_DATA_HOME": "$ProjJson\\.kilo-cache\\data"
            }
        }
"@
    }

    $WinPath = "$KitJson\\bin\\win-64;$KitJson\\env;$KitJson\\env\\Scripts;$KitJson\\env\\Library\\bin;`${env:PATH}"
    $WorkspaceJson = @"
{
    "folders": $FoldersJson,
    "settings": {
        "terminal.integrated.env.windows": {
            "PATH": "$WinPath",
            "XDG_CACHE_HOME": "`${workspaceFolder}\\.kilo-cache\\cache",
            "XDG_DATA_HOME": "`${workspaceFolder}\\.kilo-cache\\data"$ExtraVscEnv
        }$ExtraWsSettings
    }
}
"@
    Write-Utf8NoBom "kilo.code-workspace" $WorkspaceJson

    New-Item -ItemType Directory -Force -Path ".kilo\rules" | Out-Null
    Copy-Item "$KitDir\rules\embedded-core.md" ".kilo\rules\" -Force
    if (($Profile -eq "full") -and (Test-Path "$KitDir\rules\re-tools.md")) {
        Copy-Item "$KitDir\rules\re-tools.md" ".kilo\rules\" -Force
    } else {
        Remove-Item -Force ".kilo\rules\re-tools.md" -ErrorAction SilentlyContinue
    }

    $KiloJsonc = @"
{
    "mcp": {
        $CbmKiloJsonc$ReaKiloJsonc
    }
}
"@
    Write-Utf8NoBom ".kilo\kilo.jsonc" $KiloJsonc

    # Opencode CLI config is kept inside .kilo-cache so it never conflicts with Kilo Code's .kilo/kilo.jsonc.
    $OpencodeJson = @"
{
    "`$schema": "https://opencode.ai/config.json",
    "instructions": [".kilo/rules/*.md"],
    "mcp": {
        $CbmOpencodeJson$ReaOpencodeJson
    }
}
"@
    Write-Utf8NoBom ".kilo-cache\opencode.json" $OpencodeJson

    # Agent shells do not inherit terminal.integrated.env.windows, so inject the isolated toolchain PATH as a rule.
    $IsolatedEnvMd = @'
# Isolated Toolchain PATH Rules (Windows)

Kilo Code Agent shells do not inherit `terminal.integrated.env.windows` and VS Code's single-instance IPC drops the PATH injected by launcher scripts. Before running any terminal command that invokes `python`, `llvm-*`, `cppcheck`, or `binwalk` (when available), prepend the kit environment directories to `$env:PATH` (or call the executables directly from these directories).

```powershell
$env:PATH = "KIT_DIR_PLACEHOLDER\env;KIT_DIR_PLACEHOLDER\env\Library\bin;KIT_DIR_PLACEHOLDER\env\Scripts;$env:PATH"
```

Or invoke tools directly:
- `KIT_DIR_PLACEHOLDER\env\python.exe`
- `KIT_DIR_PLACEHOLDER\env\Library\bin\llvm-objdump.exe`
- `KIT_DIR_PLACEHOLDER\env\Library\bin\cppcheck.exe`
- `KIT_DIR_PLACEHOLDER\env\Scripts\binwalk.exe` (if installed)
'@.Replace("KIT_DIR_PLACEHOLDER", $KitDir)
    Write-Utf8NoBom ".kilo\rules\isolated-env.md" $IsolatedEnvMd

    if (Test-Path (Join-Path $ProjDir ".git\info")) {
        $Content = if (Test-Path $ExcludeFile) { [System.IO.File]::ReadAllText($ExcludeFile) } else { "" }
        if ($Content -notmatch [regex]::Escape($Marker)) {
            $Block = "`n$Marker`nkilo.code-workspace`nopencode.json`n.kilo/`n.kilocode/`n.kilocodeignore`n.kilo-cache/`n$EndMarker`n"
            [System.IO.File]::AppendAllText($ExcludeFile, $Block, $Utf8NoBom)
        }
    }

    Write-Host "[OK] [win-64] [$Profile] [$Action] Project template applied."
    Write-Host "     GUI (Kilo Code): Open kilo.code-workspace in VS Code"
    Write-Host "     CLI (OpenCode):  Run $KitDir\oc.ps1"
}
elseif ($Action -eq "clean") {
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue "kilo.code-workspace", "opencode.json", ".kilo", ".kilocode", ".kilocodeignore", ".kilo-cache"
    if (Test-Path $ExcludeFile) {
        $Lines = [System.IO.File]::ReadAllLines($ExcludeFile)
        $Skip = $false
        $Result = foreach ($Line in $Lines) {
            if ($Line -eq $Marker) { $Skip = $true; continue }
            if ($Line -eq $EndMarker) { $Skip = $false; continue }
            if (-not $Skip) { $Line }
        }
        [System.IO.File]::WriteAllText($ExcludeFile, (($Result -join "`n") + "`n"), $Utf8NoBom)
    }
    Write-Host "[OK] Project template and caches removed cleanly."
}
