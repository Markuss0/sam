param(
  [string]$Database = "sam_backend",
  [string]$User = "postgres",
  [string]$HostName = "localhost",
  [int]$Port = 5434
)

$psql = "C:\Program Files\PostgreSQL\15\bin\psql.exe"
if (-not (Test-Path -LiteralPath $psql)) {
  $psql = "psql"
}

Write-Host "Creating database '$Database' on ${HostName}:$Port as user '$User'..."
& $psql -h $HostName -p $Port -U $User -d postgres -c "CREATE DATABASE $Database;"

if ($LASTEXITCODE -ne 0) {
  Write-Host "If the database already exists, you can continue with npm run db:setup."
  exit $LASTEXITCODE
}

Write-Host "Database created."
