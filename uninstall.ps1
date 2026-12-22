<#
Kaldırma: uygulamayı durdurur ve kısayolları siler. Klasörü silmek size kalır.
  powershell -NoProfile -ExecutionPolicy Bypass -File uninstall.ps1
#>
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*ClaudeLimitTray.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-Process ClaudeLimitTray -ErrorAction SilentlyContinue | Stop-Process -Force
$lnk=Join-Path ([Environment]::GetFolderPath('Startup')) 'ClaudeLimitTray.lnk'
$menu=Join-Path ([Environment]::GetFolderPath('Programs')) 'Claude Limit Tray.lnk'
foreach($l in $lnk,$menu){ if(Test-Path $l){ Remove-Item $l -Force } }
Write-Host "[ok] Uygulama durduruldu ve başlangıçtan kaldırıldı. Klasörü artık silebilirsiniz."
