<#
Kurulum: ClaudeLimitTray.exe'yi derler, Başlat menüsüne ve isteğe bağlı olarak başlangıca ekler.
  powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1            # kur, başlangıca ekle, başlat
  powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -NoStartup # başlangıca ekleme
#>
param([switch]$NoStartup,[switch]$SkipTest)
$ErrorActionPreference='Stop'
$dir=$PSScriptRoot
$script=Join-Path $dir 'ClaudeLimitTray.ps1'
$exe=Join-Path $dir 'ClaudeLimitTray.exe'
if(-not (Test-Path $script)){ throw "ClaudeLimitTray.ps1 bulunamadı: $dir" }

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
Get-Process ClaudeLimitTray -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -InputObject $_ -Force; [void]$_.WaitForExit(5000) }

# Exe'yi derle (.NET Framework derleyicisi Windows ile gelir)
$csc=Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
& $csc /nologo /target:winexe "/out:$exe" "/win32icon:$dir\app.ico" "/resource:$script,ClaudeLimitTray.ps1" /r:System.Windows.Forms.dll "/r:$([PSObject].Assembly.Location)" "$dir\Launcher.cs"
if($LASTEXITCODE -ne 0){ throw 'ClaudeLimitTray.exe derlenemedi.' }
Write-Host "[ok] ClaudeLimitTray.exe derlendi."

# Tek seferlik test (limitleri ekrana yazar)
if(-not $SkipTest -and (Test-Path $cred)){
  Write-Host "`nTest:"
  & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Once
  if($LASTEXITCODE -ne 0){ Write-Host "[!] Test başarısız. Bir terminalde 'claude' açıp kapatın, sonra tekrar deneyin." -ForegroundColor Yellow }
}

# Kısayollar
function New-Shortcut($path){ $s=(New-Object -ComObject WScript.Shell).CreateShortcut($path); $s.TargetPath=$exe; $s.Arguments=''; $s.WorkingDirectory=$dir; $s.Save() }
$menu=Join-Path ([Environment]::GetFolderPath('Programs')) 'Claude Limit Tray.lnk'
New-Shortcut $menu
Write-Host "[ok] Başlat menüsüne eklendi: Claude Limit Tray"
$lnk=Join-Path ([Environment]::GetFolderPath('Startup')) 'ClaudeLimitTray.lnk'
if($NoStartup){ if(Test-Path $lnk){Remove-Item $lnk -Force}; Write-Host "[i] Başlangıca eklenmedi." }
else { New-Shortcut $lnk; Write-Host "[ok] Windows açılışında otomatik başlayacak." }

# Explorer üzerinden başlat: kurulumu çalıştıran terminal veya uygulama kapanınca tepsi uygulaması kapanmasın
explorer.exe $menu
Write-Host "[ok] Uygulama başlatıldı. Simge görünmüyorsa görev çubuğunda ^ okunun altına bakın."
