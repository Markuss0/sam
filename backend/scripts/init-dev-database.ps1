$ErrorActionPreference = "Stop"

$root = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")
$pgRoot = Join-Path $root ".postgres"
$data = Join-Path $pgRoot "data"
$log = Join-Path $pgRoot "postgres.log"
$initDb = "C:\Program Files\PostgreSQL\15\bin\initdb.exe"
$pgCtl = "C:\Program Files\PostgreSQL\15\bin\pg_ctl.exe"
$createdb = "C:\Program Files\PostgreSQL\15\bin\createdb.exe"

New-Item -ItemType Directory -Force $pgRoot | Out-Null

if (-not (Test-Path -LiteralPath $data)) {
  & $initDb -D $data -U sam -A trust -E UTF8
}

& $pgCtl -D $data -l $log -o "-p 55432" start

try {
  & $createdb -h localhost -p 55432 -U sam sam_backend
} catch {
  Write-Host "Database may already exist."
}

npm run db:setup
