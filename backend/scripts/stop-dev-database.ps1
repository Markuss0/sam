$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$data = Join-Path $root ".postgres\data"
$pgCtl = "C:\Program Files\PostgreSQL\15\bin\pg_ctl.exe"

if (-not (Test-Path -LiteralPath $data)) {
  Write-Host "Database is not initialized."
  exit 0
}

& $pgCtl -D $data stop
