# Thin forwarder: the cross-platform engine lives in scripts\tpl_core.py.
$InternalDir = $PSScriptRoot

$Python = Join-Path $InternalDir "env\python.exe"
$PythonArgs = @()
if (-not (Test-Path -LiteralPath $Python)) {
    if (Get-Command python -ErrorAction SilentlyContinue) {
        $Python = "python"
    } elseif (Get-Command py -ErrorAction SilentlyContinue) {
        $Python = "py"
        $PythonArgs = @("-3")
    } else {
        Write-Host "[ERROR] Python 3 not found. Run init.ps1 first or install Python 3." -ForegroundColor Red
        exit 1
    }
}

& $Python @PythonArgs (Join-Path $InternalDir "scripts\tpl_core.py") @args
exit $LASTEXITCODE