$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$data = Join-Path $root ".postgres\data"
$log = Join-Path $root ".postgres\postgres.log"
$pgCtl = "C:\Program Files\PostgreSQL\15\bin\pg_ctl.exe"

if (-not (Test-Path -LiteralPath $data)) {
  throw "Database is not initialized. Run .\scripts\init-dev-database.ps1 first."
}

& $pgCtl -D $data -l $log -o "-p 55432" start
