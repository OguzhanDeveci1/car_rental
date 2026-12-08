# =============================================================
# Araç Kiralama Sistemi — Kurulum betiği (Windows PowerShell)
# public şemasını sıfırlar, sql/ dosyalarını numara sırasıyla çalıştırır.
#
# Kullanım:
#   .\kur.ps1        -> tüm dosyalar
#   .\kur.ps1 03     -> 01, 02, 03
# Betik çalıştırma engelliyse:
#   powershell -ExecutionPolicy Bypass -File .\kur.ps1 03
# =============================================================
param([string]$Kadar)

$ErrorActionPreference = 'Continue'   # hatalar $LASTEXITCODE ile elle kontrol ediliyor
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Set-Location $PSScriptRoot

function Stop-Kurulum([string]$Mesaj) {
    Write-Host "HATA: $Mesaj" -ForegroundColor Red
    exit 1
}

# ---- .env oku ----
if (-not (Test-Path .env)) { Stop-Kurulum ".env bulunamadı. Önce: Copy-Item .env.example .env" }
$cfg = @{}
foreach ($line in Get-Content .env -Encoding UTF8) {
    $line = $line.Trim()
    if ($line -eq '' -or $line.StartsWith('#') -or -not $line.Contains('=')) { continue }
    $i = $line.IndexOf('=')
    $cfg[$line.Substring(0, $i).Trim()] = $line.Substring($i + 1).Trim().Trim('"')
}
if (-not $cfg['POSTGRES_USER'])     { Stop-Kurulum ".env içinde POSTGRES_USER yok" }
if (-not $cfg['POSTGRES_PASSWORD']) { Stop-Kurulum ".env içinde POSTGRES_PASSWORD yok" }
$db   = if ($cfg['POSTGRES_DB'])   { $cfg['POSTGRES_DB'] }   else { 'arac_kiralama' }
$mode = if ($cfg['PSQL_MODE'])     { $cfg['PSQL_MODE'] }     else { 'docker' }
$dbHost = if ($cfg['POSTGRES_HOST']) { $cfg['POSTGRES_HOST'] } else { 'localhost' }
$port = if ($cfg['POSTGRES_PORT']) { $cfg['POSTGRES_PORT'] } else { '5432' }

# ---- Parametre: hangi dosyaya kadar ----
$limit = $null
if ($Kadar) {
    if ($Kadar -notmatch '^\d+$') { Stop-Kurulum "Parametre bir dosya numarası olmalı (örn: 03)." }
    $limit = [int]$Kadar
}

# ---- Çalıştırılacak dosyalar ----
$files = @(Get-ChildItem sql -Filter '*.sql' |
    Where-Object { $_.Name -match '^(\d{2})_' } |
    Where-Object { ($null -eq $limit) -or ([int]($_.Name.Substring(0, 2)) -le $limit) } |
    Sort-Object Name)
if ($files.Count -eq 0) { Stop-Kurulum "Çalıştırılacak SQL dosyası bulunamadı." }
if ($null -ne $limit -and -not ($files | Where-Object { [int]($_.Name.Substring(0, 2)) -eq $limit })) {
    Stop-Kurulum ("{0:D2} numaralı dosya yok." -f $limit)
}

# ---- psql komutu ----
$env:PGCLIENTENCODING = 'UTF8'
$psqlArgs = @('-X', '-q', '-v', 'ON_ERROR_STOP=1', '-U', $cfg['POSTGRES_USER'], '-d', $db)
if ($mode -eq 'docker') {
    $running = docker compose ps --status running --services 2>$null
    if (-not ($running -contains 'db')) { Stop-Kurulum "'db' container'ı çalışmıyor. Önce: docker compose up -d" }
    $exe = 'docker'
    $psqlArgs = @('compose', 'exec', '-T', 'db', 'psql') + $psqlArgs
    $sqlDir = '/sql'
} elseif ($mode -eq 'local') {
    $env:PGPASSWORD = $cfg['POSTGRES_PASSWORD']
    $exe = 'psql'
    $psqlArgs = @('-h', $dbHost, '-p', $port) + $psqlArgs
    $sqlDir = 'sql'
} else {
    Stop-Kurulum "PSQL_MODE 'docker' ya da 'local' olmalı (şu an: $mode)."
}
# Demo kullanıcı şifresi (08). .env'de yoksa 08'deki geliştirme varsayılanı kullanılır.
if ($cfg['DEMO_SIFRE']) { $psqlArgs += @('-v', "demo_sifre=$($cfg['DEMO_SIFRE'])") }

# ---- 1) public şemasını sıfırla ----
Write-Host "==> public şeması sıfırlanıyor ($db)" -ForegroundColor Cyan
$reset = 'SET client_min_messages = warning; DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public AUTHORIZATION pg_database_owner; GRANT USAGE ON SCHEMA public TO PUBLIC;'
& $exe @psqlArgs -c $reset
if ($LASTEXITCODE -ne 0) { Stop-Kurulum "public şeması sıfırlanamadı." }

# ---- 2) SQL dosyalarını sırayla çalıştır ----
foreach ($f in $files) {
    Write-Host "==> $($f.Name)" -ForegroundColor Cyan
    & $exe @psqlArgs -f "$sqlDir/$($f.Name)"
    if ($LASTEXITCODE -ne 0) { Stop-Kurulum "sql/$($f.Name) dosyasında hata oluştu, kurulum durduruldu." }
}

Write-Host "==> Tamamlandı: $($files.Count) dosya çalıştırıldı." -ForegroundColor Green
