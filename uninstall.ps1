<#
Kaldırma: uygulamayı durdurur ve başlangıç kısayolunu siler. Klasörü silmek size kalır.
  powershell -NoProfile -ExecutionPolicy Bypass -File uninstall.ps1
#>
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*ClaudeLimitTray.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
$lnk=Join-Path ([Environment]::GetFolderPath('Startup')) 'ClaudeLimitTray.lnk'
if(Test-Path $lnk){ Remove-Item $lnk -Force }
Write-Host "[ok] Uygulama durduruldu ve başlangıçtan kaldırıldı. Klasörü artık silebilirsiniz."
