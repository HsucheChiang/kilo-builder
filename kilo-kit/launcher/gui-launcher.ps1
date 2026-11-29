Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$InternalDir = $PSScriptRoot
$StateFile   = Join-Path $InternalDir ".state.json"
$ProfileFile = Join-Path $InternalDir ".active-profile"
$EnvDir      = Join-Path $InternalDir "env"

function Load-State {
    $default = [ordered]@{ recent = @(); lastProfile = "core"; lastHost = ""; lastRemote = "" }
    if (Test-Path $StateFile) {
        try {
            $obj = Get-Content $StateFile -Raw | ConvertFrom-Json
            if ($obj.recent)      { $default.recent      = @($obj.recent) }
            if ($obj.lastProfile) { $default.lastProfile = [string]$obj.lastProfile }
            if ($obj.lastHost)    { $default.lastHost    = [string]$obj.lastHost }
            if ($obj.lastRemote)  { $default.lastRemote  = [string]$obj.lastRemote }
        } catch {}
    }
    return $default
}

function Save-State($st) {
    try {
        $json = $st | ConvertTo-Json -Depth 4
        [IO.File]::WriteAllText($StateFile, $json, [Text.UTF8Encoding]::new($false))
    } catch {}
}

function Get-SshHosts {
    $cfg = Join-Path $env:USERPROFILE ".ssh\config"
    $list = New-Object System.Collections.Generic.List[string]
    if (Test-Path $cfg) {
        foreach ($line in (Get-Content $cfg)) {
            if ($line -match '^\s*Host\s+(.+)$') {
                foreach ($h in ($Matches[1].Trim() -split '\s+')) {
                    if ($h -and ($h -notmatch '[*?]') -and (-not $list.Contains($h))) {
                        $list.Add($h)
                    }
                }
            }
        }
    }
    return $list
}

function Ensure-Profile([string]$TargetProfile, [System.Windows.Forms.Label]$StatusLbl) {
    $cur = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "" }
    if ((Test-Path $EnvDir) -and ($cur -eq $TargetProfile)) { return $true }

    $StatusLbl.Text = "First-time setup / switching to '$TargetProfile' (please wait for extraction window)..."
    $StatusLbl.Refresh()
    $p = Start-Process -FilePath "powershell.exe" `
        -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", (Join-Path $InternalDir "init.ps1"), "-Profile", $TargetProfile) `
        -Wait -PassThru
    return ($p.ExitCode -eq 0)
}

function Ensure-RemoteCbm([string]$SshHost, [System.Windows.Forms.Label]$StatusLbl) {
    $localBin = Join-Path $InternalDir "remote-bin\codebase-memory-mcp"
    $StatusLbl.Text = "Checking SSH & remote cbm on '$SshHost'..."
    $StatusLbl.Refresh()

    & ssh -o BatchMode=yes -o ConnectTimeout=5 $SshHost "test -x ~/.kilo-remote/codebase-memory-mcp" 2>$null
    if ($LASTEXITCODE -eq 0) { return $true }

    & ssh -o BatchMode=yes -o ConnectTimeout=5 $SshHost "mkdir -p ~/.kilo-remote" 2>$null
    if ($LASTEXITCODE -ne 0) {
        [System.Windows.Forms.MessageBox]::Show(
            "Cannot connect to '$SshHost' without password.`nPlease verify ~/.ssh/config and passwordless SSH key auth (ssh $SshHost).",
            "SSH Connection Failed", "OK", "Error"
        ) | Out-Null
        return $false
    }

    if (Test-Path $localBin) {
        $StatusLbl.Text = "Auto-deploying remote cbm binary to '$SshHost' (one-time)..."
        $StatusLbl.Refresh()
        & scp -q $localBin "${SshHost}:~/.kilo-remote/codebase-memory-mcp"
        if ($LASTEXITCODE -ne 0) { return $false }
        & ssh -o BatchMode=yes $SshHost "chmod +x ~/.kilo-remote/codebase-memory-mcp" 2>$null
        return ($LASTEXITCODE -eq 0)
    }
    return $true
}

function Apply-Project([string]$ProjDir, [string]$Profile, [bool]$IsHybrid, [string]$SshHost, [string]$RemotePath, [System.Windows.Forms.Label]$StatusLbl) {
    if ([string]::IsNullOrWhiteSpace($ProjDir) -or (-not (Test-Path $ProjDir -PathType Container))) {
        [System.Windows.Forms.MessageBox]::Show("Please select a valid local project folder.", "kilo-kit", "OK", "Warning") | Out-Null
        return $false
    }
    if (-not (Ensure-Profile $Profile $StatusLbl)) {
        [System.Windows.Forms.MessageBox]::Show("Environment initialization failed.", "kilo-kit", "OK", "Error") | Out-Null
        return $false
    }
    if ($IsHybrid) {
        if ([string]::IsNullOrWhiteSpace($SshHost) -or [string]::IsNullOrWhiteSpace($RemotePath)) {
            [System.Windows.Forms.MessageBox]::Show("Please fill in both SSH Host and Remote Path for Hybrid mode.", "kilo-kit", "OK", "Warning") | Out-Null
            return $false
        }
        if (-not (Ensure-RemoteCbm $SshHost $StatusLbl)) { return $false }
    }

    $StatusLbl.Text = "Applying project template..."
    $StatusLbl.Refresh()
    Push-Location $ProjDir
    try {
        if ($IsHybrid) {
            [IO.File]::WriteAllText((Join-Path $ProjDir ".kilo-hybrid.env"), "SSH_HOST=$SshHost`nREMOTE_PATH=$RemotePath`n", [Text.UTF8Encoding]::new($false))
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") apply-hybrid $SshHost $RemotePath | Out-Null
        } else {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") apply | Out-Null
        }
        if ($LASTEXITCODE -ne 0) { throw "kilo-tpl failed" }
    }
    catch {
        [System.Windows.Forms.MessageBox]::Show("Failed to apply template: $_", "kilo-kit", "OK", "Error") | Out-Null
        return $false
    }
    finally {
        Pop-Location
    }
    return $true
}

# --- Build Form ---
$state = Load-State
$curProf = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { $state.lastProfile }

$form = New-Object System.Windows.Forms.Form
$form.Text = "kilo-kit Launcher"
$form.Size = New-Object System.Drawing.Size(540, 345)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)

$lblProj = New-Object System.Windows.Forms.Label
$lblProj.Text = "Local Project / Board Hub Folder:"
$lblProj.Location = New-Object System.Drawing.Point(16, 15)
$lblProj.AutoSize = $true
$form.Controls.Add($lblProj)

$cmbProj = New-Object System.Windows.Forms.ComboBox
$cmbProj.Location = New-Object System.Drawing.Point(16, 38)
$cmbProj.Size = New-Object System.Drawing.Size(410, 26)
foreach ($r in $state.recent) { if ($r) { [void]$cmbProj.Items.Add($r) } }
if ($cmbProj.Items.Count -gt 0) { $cmbProj.SelectedIndex = 0 }
$form.Controls.Add($cmbProj)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = "Browse..."
$btnBrowse.Location = New-Object System.Drawing.Point(434, 37)
$btnBrowse.Size = New-Object System.Drawing.Size(80, 27)
$form.Controls.Add($btnBrowse)

$chkFull = New-Object System.Windows.Forms.CheckBox
$chkFull.Text = "Enable FULL Profile (LLVM / Ghidra / REA Reverse Engineering)"
$chkFull.Location = New-Object System.Drawing.Point(16, 76)
$chkFull.Size = New-Object System.Drawing.Size(490, 24)
$chkFull.Checked = ($curProf -eq "full")
$form.Controls.Add($chkFull)

$chkHybrid = New-Object System.Windows.Forms.CheckBox
$chkHybrid.Text = "Hybrid Mode: Mount Remote Linux Repo + Auto-Deploy Remote cbm"
$chkHybrid.Location = New-Object System.Drawing.Point(16, 104)
$chkHybrid.Size = New-Object System.Drawing.Size(490, 24)
$form.Controls.Add($chkHybrid)

$grpHybrid = New-Object System.Windows.Forms.GroupBox
$grpHybrid.Text = "Remote Linux Settings (from ~/.ssh/config)"
$grpHybrid.Location = New-Object System.Drawing.Point(16, 134)
$grpHybrid.Size = New-Object System.Drawing.Size(498, 84)
$grpHybrid.Enabled = $false
$form.Controls.Add($grpHybrid)

$lblHost = New-Object System.Windows.Forms.Label
$lblHost.Text = "SSH Host:"
$lblHost.Location = New-Object System.Drawing.Point(12, 24)
$lblHost.Size = New-Object System.Drawing.Size(75, 22)
$grpHybrid.Controls.Add($lblHost)

$cmbHost = New-Object System.Windows.Forms.ComboBox
$cmbHost.Location = New-Object System.Drawing.Point(92, 21)
$cmbHost.Size = New-Object System.Drawing.Size(392, 24)
foreach ($h in (Get-SshHosts)) { [void]$cmbHost.Items.Add($h) }
if ($state.lastHost) { $cmbHost.Text = $state.lastHost }
$grpHybrid.Controls.Add($cmbHost)

$lblRemote = New-Object System.Windows.Forms.Label
$lblRemote.Text = "Remote Path:"
$lblRemote.Location = New-Object System.Drawing.Point(12, 53)
$lblRemote.Size = New-Object System.Drawing.Size(80, 22)
$grpHybrid.Controls.Add($lblRemote)

$txtRemote = New-Object System.Windows.Forms.TextBox
$txtRemote.Location = New-Object System.Drawing.Point(92, 50)
$txtRemote.Size = New-Object System.Drawing.Size(392, 24)
$txtRemote.Text = if ($state.lastRemote) { $state.lastRemote } else { "/home/user/workspace" }
$grpHybrid.Controls.Add($txtRemote)

$btnVscode = New-Object System.Windows.Forms.Button
$btnVscode.Text = "Start VS Code (Kilo Code)"
$btnVscode.Location = New-Object System.Drawing.Point(16, 230)
$btnVscode.Size = New-Object System.Drawing.Size(185, 36)
$btnVscode.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnVscode)

$btnOc = New-Object System.Windows.Forms.Button
$btnOc.Text = "Launch OpenCode (CLI)"
$btnOc.Location = New-Object System.Drawing.Point(210, 230)
$btnOc.Size = New-Object System.Drawing.Size(155, 36)
$form.Controls.Add($btnOc)

$btnDoctor = New-Object System.Windows.Forms.Button
$btnDoctor.Text = "Doctor"
$btnDoctor.Location = New-Object System.Drawing.Point(374, 230)
$btnDoctor.Size = New-Object System.Drawing.Size(66, 36)
$form.Controls.Add($btnDoctor)

$btnClean = New-Object System.Windows.Forms.Button
$btnClean.Text = "Clean"
$btnClean.Location = New-Object System.Drawing.Point(448, 230)
$btnClean.Size = New-Object System.Drawing.Size(66, 36)
$form.Controls.Add($btnClean)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "Ready. (Zero-pollution mode: all tools isolated inside _internal)"
$lblStatus.Location = New-Object System.Drawing.Point(16, 276)
$lblStatus.Size = New-Object System.Drawing.Size(498, 24)
$lblStatus.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($lblStatus)

# --- Events ---
function Load-HybridEnvFromDir([string]$dir) {
    $envFile = Join-Path $dir ".kilo-hybrid.env"
    if (Test-Path $envFile) {
        foreach ($line in (Get-Content $envFile)) {
            if ($line -match '^SSH_HOST=(.+)$')    { $cmbHost.Text   = $Matches[1].Trim() }
            if ($line -match '^REMOTE_PATH=(.+)$') { $txtRemote.Text = $Matches[1].Trim() }
        }
        $chkHybrid.Checked = $true
    }
}

$cmbProj.Add_SelectedIndexChanged({ Load-HybridEnvFromDir $cmbProj.Text })
$chkHybrid.Add_CheckedChanged({ $grpHybrid.Enabled = $chkHybrid.Checked })

$btnBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "Select Local Project or Board Control Folder"
    if (Test-Path $cmbProj.Text) { $dlg.SelectedPath = $cmbProj.Text }
    if ($dlg.ShowDialog() -eq "OK") {
        $cmbProj.Text = $dlg.SelectedPath
        Load-HybridEnvFromDir $dlg.SelectedPath
    }
})

function Record-State($proj, $prof, $h, $r) {
    $rec = @($proj) + @($state.recent | Where-Object { $_ -and ($_ -ne $proj) }) | Select-Object -First 8
    $state.recent = $rec
    $state.lastProfile = $prof
    if ($h) { $state.lastHost = $h }
    if ($r) { $state.lastRemote = $r }
    Save-State $state
}

$btnVscode.Add_Click({
    $proj = $cmbProj.Text.Trim()
    $prof = if ($chkFull.Checked) { "full" } else { "core" }
    if (Apply-Project $proj $prof $chkHybrid.Checked $cmbHost.Text.Trim() $txtRemote.Text.Trim() $lblStatus) {
        Record-State $proj $prof $cmbHost.Text.Trim() $txtRemote.Text.Trim()
        $ws = Join-Path $proj "kilo.code-workspace"
        $lblStatus.Text = "Opening VS Code workspace..."
        $lblStatus.Refresh()
        $codeCmd = Get-Command "code.cmd","code" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($codeCmd) {
            Start-Process -FilePath $codeCmd.Source -ArgumentList "`"$ws`"" -WindowStyle Hidden
        } else {
            Start-Process -FilePath $ws
        }
        $form.Close()
    }
})

$btnOc.Add_Click({
    $proj = $cmbProj.Text.Trim()
    $prof = if ($chkFull.Checked) { "full" } else { "core" }
    if (Apply-Project $proj $prof $chkHybrid.Checked $cmbHost.Text.Trim() $txtRemote.Text.Trim() $lblStatus) {
        Record-State $proj $prof $cmbHost.Text.Trim() $txtRemote.Text.Trim()
        $ocScript = Join-Path $InternalDir "oc.ps1"
        Start-Process -FilePath "powershell.exe" -WorkingDirectory $proj -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", $ocScript)
        $form.Close()
    }
})

$btnDoctor.Add_Click({
    $lines = New-Object System.Collections.Generic.List[string]
    $ap = if (Test-Path $ProfileFile) { (Get-Content $ProfileFile -Raw).Trim() } else { "not initialized" }
    $lines.Add("Active Profile : $ap")
    $lines.Add("Env Extracted  : $(Test-Path $EnvDir)")
    $lines.Add("Remote cbm Bin : $(Test-Path (Join-Path $InternalDir 'remote-bin\codebase-memory-mcp'))")
    $codeCmd = Get-Command "code.cmd","code" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($codeCmd) {
        $exts = (& $codeCmd.Source --list-extensions 2>$null) -join "`n"
        $lines.Add("VS Code CLI    : Found")
        $lines.Add("  - Kilo Code  : $($exts -match 'kilocode')")
        $lines.Add("  - RemoteBridge: $($exts -match 'remote-bridge')")
    } else {
        $lines.Add("VS Code CLI    : Not in PATH")
    }
    if ($chkHybrid.Checked -and $cmbHost.Text.Trim()) {
        & ssh -o BatchMode=yes -o ConnectTimeout=5 $cmbHost.Text.Trim() "true" 2>$null
        $lines.Add("SSH ($($cmbHost.Text.Trim())) : $(if ($LASTEXITCODE -eq 0) {'OK (Passwordless)'} else {'FAILED'})")
    }
    [System.Windows.Forms.MessageBox]::Show(($lines -join "`n"), "kilo-kit Doctor", "OK", "Information") | Out-Null
})

$btnClean.Add_Click({
    $proj = $cmbProj.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($proj) -or (-not (Test-Path $proj -PathType Container))) { return }
    Push-Location $proj
    try {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InternalDir "kilo-tpl.ps1") clean | Out-Null
        Remove-Item -Force -ErrorAction SilentlyContinue ".kilo-hybrid.env"
        $lblStatus.Text = "Cleaned all kilo-kit files from $proj"
    } finally { Pop-Location }
})

if ($cmbProj.Text) { Load-HybridEnvFromDir $cmbProj.Text }
[void]$form.ShowDialog()