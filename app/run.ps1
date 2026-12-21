# app/run.ps1 - ilovani app\.env dagi kalitlar bilan ishga tushirish
# Ishlatish:  .\run.ps1              (Chrome, veb)
#             .\run.ps1 -Device web-server   (brauzerda ochish uchun)
#             .\run.ps1 -Device android      (ulangan Android telefon/emulyator)
param([string]$Device = "chrome", [int]$WebPort = 53308)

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
} elseif ($Device -eq "web-server" -or $Device -eq "chrome" -or $Device -eq "edge") {
  # Veb uchun port doim bir xil: aks holda brauzer "boshqa qurilma" deb hisoblaydi.
  flutter run -d $Device --web-port $WebPort --dart-define=SUPABASE_URL=$url --dart-define=SUPABASE_ANON_KEY=$key
} else {
  flutter run -d $Device --dart-define=SUPABASE_URL=$url --dart-define=SUPABASE_ANON_KEY=$key
}
