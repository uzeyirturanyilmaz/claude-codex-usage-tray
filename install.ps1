<#
Kurulum: tepsi uygulamasını bu klasörden çalıştırır, isteğe bağlı olarak başlangıca ekler.
  powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1            # kur, başlangıca ekle, başlat
  powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -NoStartup # başlangıca ekleme
#>
param([switch]$NoStartup,[switch]$SkipTest)
$ErrorActionPreference='Stop'
$dir=$PSScriptRoot
$script=Join-Path $dir 'ClaudeLimitTray.ps1'
$vbs=Join-Path $dir 'start.vbs'
if(-not (Test-Path $script) -or -not (Test-Path $vbs)){ throw "ClaudeLimitTray.ps1 veya start.vbs bulunamadı: $dir" }

# İnternetten indirilen dosyaların engelini kaldır
Get-ChildItem $dir -File | Unblock-File -ErrorAction SilentlyContinue

# Ön koşullar
$cred=Join-Path $HOME '.claude\.credentials.json'
if(Test-Path $cred){ Write-Host "[ok] Claude Code girişi bulundu." }
else { Write-Host "[!] $cred yok. Claude Code'u kurup bir kez 'claude' ile giriş yapın; Claude simgesi o zamana kadar hata gösterir." -ForegroundColor Yellow }
$codexHome=if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}
if(Test-Path (Join-Path $codexHome 'sessions')){ Write-Host "[ok] Codex bulundu; Codex simgesi de gösterilecek." }
else { Write-Host "[i] Codex bulunamadı; yalnızca Claude simgesi gösterilecek." }

# Çalışan eski kopyayı durdur
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*ClaudeLimitTray.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

# Tek seferlik test (limitleri ekrana yazar)
if(-not $SkipTest -and (Test-Path $cred)){
  Write-Host "`nTest:"
  & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Once
  if($LASTEXITCODE -ne 0){ Write-Host "[!] Test başarısız. Bir terminalde 'claude' açıp kapatın, sonra tekrar deneyin." -ForegroundColor Yellow }
}

# Başlangıç kısayolu
$lnk=Join-Path ([Environment]::GetFolderPath('Startup')) 'ClaudeLimitTray.lnk'
if($NoStartup){ if(Test-Path $lnk){Remove-Item $lnk -Force}; Write-Host "[i] Başlangıca eklenmedi." }
else {
  $w=New-Object -ComObject WScript.Shell; $s=$w.CreateShortcut($lnk)
  $s.TargetPath='wscript.exe'; $s.Arguments='"'+$vbs+'"'; $s.WorkingDirectory=$dir; $s.Save()
  Write-Host "[ok] Windows açılışında otomatik başlayacak."
}

# Başlat
Start-Process wscript.exe -ArgumentList ('"'+$vbs+'"')
Write-Host "[ok] Uygulama başlatıldı. Simge görünmüyorsa görev çubuğunda ^ okunun altına bakın."
