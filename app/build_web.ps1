# app/build_web.ps1 - sayt (veb) uchun tayyor fayllarni yig'ish
# Ishlatish:  .\build_web.ps1
# Natija:     app\build\web papkasi (uni Netlify Drop ga yuklaysiz)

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
flutter build web --release --dart-define=SUPABASE_URL=$url --dart-define=SUPABASE_ANON_KEY=$key
if ($LASTEXITCODE -ne 0) {
  Write-Host "Yig'ishda xato. Yuqoridagi xabarni tekshiring." -ForegroundColor Red
  exit 1
}

Write-Host ""
Write-Host "Tayyor: $(Join-Path $PSScriptRoot 'build\web')" -ForegroundColor Green
Write-Host "Shu papkani https://app.netlify.com/drop ga drag-and-drop qiling."
