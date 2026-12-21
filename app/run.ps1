# app/run.ps1 - ilovani app\.env dagi kalitlar bilan ishga tushirish
# Ishlatish:  .\run.ps1              (Chrome, veb)
#             .\run.ps1 -Device android   (ulangan Android telefon/emulyator)
param([string]$Device = "chrome")

$ErrorActionPreference = "Stop"
$envPath = Join-Path $PSScriptRoot ".env"
if (-not (Test-Path $envPath)) {
  Write-Host "app\.env topilmadi. app\.env.example dan nusxa oling va to'ldiring." -ForegroundColor Yellow
  exit 1
}

$url = ""
$key = ""
Get-Content $envPath | ForEach-Object {
  if ($_ -match '^\s*SUPABASE_URL\s*=\s*(.+)$') { $url = $Matches[1].Trim() }
  if ($_ -match '^\s*SUPABASE_ANON_KEY\s*=\s*(.+)$') { $key = $Matches[1].Trim() }
}
if (-not $url -or -not $key) {
  Write-Host "app\.env da SUPABASE_URL yoki SUPABASE_ANON_KEY bo'sh." -ForegroundColor Yellow
  exit 1
}

Set-Location $PSScriptRoot
if ($Device -eq "android") {
  flutter run --dart-define=SUPABASE_URL=$url --dart-define=SUPABASE_ANON_KEY=$key
} else {
  flutter run -d $Device --dart-define=SUPABASE_URL=$url --dart-define=SUPABASE_ANON_KEY=$key
}
