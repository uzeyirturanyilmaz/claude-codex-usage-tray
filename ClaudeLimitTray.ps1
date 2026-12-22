param([switch]$Once,[string]$Preview,[string]$IconFile,[string]$ExePath)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$credPath=Join-Path $HOME '.claude\.credentials.json'
$clientId='9d1c250a-e61b-44d9-88ed-5944d1962f5e'
function Save-Credentials($doc) {
  $tmp=$credPath+'.tmp.'+[guid]::NewGuid().ToString('N')
  $json=ConvertTo-Json -InputObject $doc -Depth 100
  [IO.File]::WriteAllText($tmp,$json,(New-Object Text.UTF8Encoding($false)))
  try { if(Test-Path -LiteralPath $credPath) { [IO.File]::Replace($tmp,$credPath,[NullString]::Value) } else { [IO.File]::Move($tmp,$credPath) } } finally { if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force} }
}
function Read-Creds { Get-Content -Raw -LiteralPath $credPath | ConvertFrom-Json }
$script:refreshBackoffMin=0; $script:nextRefreshAt=[DateTime]::MinValue
function Refresh-Token($doc) {
  # Sunucuyu yormamak için: başarısız yenilemeden sonra 15 dk, sonra 30, 60, en çok 120 dk bekle
  if([DateTime]::Now -lt $script:nextRefreshAt){ throw ("Anahtar yenilenemedi; {0:HH:mm}'de tekrar denenecek. Hemen düzeltmek için bir terminalde 'claude' açıp kapatın." -f $script:nextRefreshAt) }
  $body=@{grant_type='refresh_token';refresh_token=$doc.claudeAiOauth.refreshToken;client_id=$clientId} | ConvertTo-Json -Compress
  $x=$null; $lastErr=$null
  foreach($url in @('https://platform.claude.com/v1/oauth/token','https://console.anthropic.com/v1/oauth/token')) {
    try { $x=Invoke-RestMethod -Method Post -Uri $url -ContentType 'application/json' -Body $body -UserAgent 'ClaudeLimitTray'; break }
    catch { $lastErr=$_ }
  }
  if(!$x -or !$x.access_token -or !$x.refresh_token){
    $script:refreshBackoffMin=if($script:refreshBackoffMin -eq 0){15}else{[Math]::Min(120,$script:refreshBackoffMin*2)}
    $script:nextRefreshAt=[DateTime]::Now.AddMinutes($script:refreshBackoffMin)
    $why=if($lastErr -and "$lastErr" -match 'rate_limit'){'sunucu şimdilik reddediyor (rate limit)'}else{'yenileme başarısız'}
    throw ("Anahtar süresi doldu, $why. {0:HH:mm}'de tekrar denenecek; hemen düzeltmek için 'claude' açıp kapatın." -f $script:nextRefreshAt)
  }
  $script:refreshBackoffMin=0; $script:nextRefreshAt=[DateTime]::MinValue
  $doc.claudeAiOauth.accessToken=$x.access_token; $doc.claudeAiOauth.refreshToken=$x.refresh_token
  $doc.claudeAiOauth.expiresAt=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()+([long]$x.expires_in*1000)
  Save-Credentials $doc
}
function Get-Usage {
  $d=Read-Creds   # her seferinde yeniden oku: Claude Code anahtarı kendisi yenilemiş olabilir
  $refreshed=$false
  if([long]$d.claudeAiOauth.expiresAt -lt [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()+60000){ Refresh-Token $d; $refreshed=$true }
  for($i=0;$i -lt 2;$i++) {
    try { return Invoke-RestMethod -Method Get -Uri 'https://api.anthropic.com/api/oauth/usage' -UserAgent 'ClaudeLimitTray' -Headers @{Authorization="Bearer $($d.claudeAiOauth.accessToken)";'anthropic-beta'='oauth-2025-04-20'} }
    catch { if($i -eq 0 -and -not $refreshed -and $_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 401){ $d=Read-Creds; Refresh-Token $d; $refreshed=$true; continue }; throw }
  }
}
function Get-Pct($w){ if(!$w){return 0}; if($w.resets_at){ try{ if([DateTimeOffset]::Parse([string]$w.resets_at) -lt [DateTimeOffset]::Now){return 0} }catch{} }; [double]$w.utilization }
function Fmt-Reset($v) { if(!$v){return 'bilinmiyor'}; try{return ([DateTimeOffset]::Parse($v).ToLocalTime().ToString('ddd HH:mm'))}catch{return [string]$v} }
function Fmt-Left($v) { if(!$v){return ''}; try{$t=[DateTimeOffset]::Parse($v)-[DateTimeOffset]::Now; if($t.TotalMinutes -lt 0){return 'sıfırlandı'}; if($t.TotalDays -ge 1){return ('{0}g {1}s sonra' -f [int][Math]::Floor($t.TotalDays),$t.Hours)}; return ('{0}s {1}dk sonra' -f [int][Math]::Floor($t.TotalHours),$t.Minutes)}catch{return ''} }
function Get-DetailText($u) {
  $nl=[Environment]::NewLine
  $s='5 saat: {0}%  —  {1} ({2})' -f $u.five_hour.utilization,(Fmt-Reset $u.five_hour.resets_at),(Fmt-Left $u.five_hour.resets_at)
  $s+=$nl+('Haftalık: {0}%  —  {1} ({2})' -f $u.seven_day.utilization,(Fmt-Reset $u.seven_day.resets_at),(Fmt-Left $u.seven_day.resets_at))
  foreach($p in $u.PSObject.Properties){ if($p.Name -like 'seven_day_*' -and $p.Value -and $null -ne $p.Value.utilization){ $s+=$nl+('{0}: {1}%  —  {2}' -f ($p.Name -replace '^seven_day_','Haftalık '),$p.Value.utilization,(Fmt-Reset $p.Value.resets_at)) } }
  return $s
}
if($Once){$u=Get-Usage; Get-DetailText $u; exit}
Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing
if(-not ('CLT.Native' -as [type])){
Add-Type -Namespace CLT -Name Native -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int val, int size);
'@
}

# --- Codex limitleri: ~/.codex/sessions içindeki son rate_limits olayı (son Codex çağrısı itibarıyla) ---
function Get-CodexUsage {
  $codexHome=if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}
  $files=@(Get-ChildItem (Join-Path $codexHome 'sessions') -Recurse -Filter *.jsonl -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 15)
  $hit=$null; $file=$null
  foreach($f in $files){ $hit=Select-String -LiteralPath $f.FullName -Pattern '"rate_limits":\{"' -ErrorAction SilentlyContinue | Select-Object -Last 1; if($hit){$file=$f;break} }
  if(!$hit){ throw 'Codex verisi yok (Codex bir kez çalışmalı)' }
  $ev=$hit.Line | ConvertFrom-Json
  $rl=if($ev.payload.rate_limits){$ev.payload.rate_limits}elseif($ev.msg.rate_limits){$ev.msg.rate_limits}else{$ev.rate_limits}
  $win={ param($w) if(!$w){return [pscustomobject]@{utilization=0;resets_at=$null}}
    $r=[DateTimeOffset]::FromUnixTimeSeconds([long]$w.resets_at); $p=[double]$w.used_percent
    if($r -lt [DateTimeOffset]::Now){$p=0}
    [pscustomobject]@{utilization=$p;resets_at=$r.ToString('o')} }
  [pscustomobject]@{ five_hour=(& $win $rl.primary); seven_day=(& $win $rl.secondary); asof=$file.LastWriteTime; plan=$rl.plan_type }
}

# --- Apple tarzı renkler (koyu mod sistem renkleri) ---
$C_bg   =[Drawing.Color]::FromArgb(28,28,30)
$C_sub  =[Drawing.Color]::FromArgb(152,152,157)
$C_gray =[Drawing.Color]::FromArgb(142,142,147)
$C_green=[Drawing.Color]::FromArgb(48,209,88)
$C_orange=[Drawing.Color]::FromArgb(255,159,10)
$C_red  =[Drawing.Color]::FromArgb(255,69,58)
$C_week =[Drawing.Color]::FromArgb(100,210,255)
$C_purple=[Drawing.Color]::FromArgb(191,90,242)
# Marka renkleri: Claude turuncu, Codex mavi (dış halka koyu ton, iç halka açık ton)
$C_claude=[Drawing.Color]::FromArgb(217,119,87);  $C_claudeLt=[Drawing.Color]::FromArgb(244,176,140)
$C_codex =[Drawing.Color]::FromArgb(10,132,255);  $C_codexLt =[Drawing.Color]::FromArgb(100,210,255)
function Get-RingColor([double]$p,[Drawing.Color]$base){ if($p -ge 80){$C_red}else{$base} }
function Get-LevelColor([double]$p){ if($p -lt 50){$C_green}elseif($p -lt 80){$C_orange}else{$C_red} }

$installed=@((New-Object Drawing.Text.InstalledFontCollection).Families | ForEach-Object Name)
function New-UiFont([string[]]$names,[float]$size,[Drawing.FontStyle]$style='Regular'){
  foreach($n in $names){ if($installed -contains $n){ return New-Object Drawing.Font($n,$size,$style,[Drawing.GraphicsUnit]::Point) } }
  New-Object Drawing.Font('Segoe UI',$size,$style,[Drawing.GraphicsUnit]::Point)
}
$F_title=New-UiFont @('Segoe UI Semibold','Segoe UI') 11
$F_big  =New-UiFont @('Segoe UI Semibold','Segoe UI') 22
$F_label=New-UiFont @('Segoe UI') 9.5
$F_small=New-UiFont @('Segoe UI') 9

function New-RoundPath([float]$x,[float]$y,[float]$w,[float]$h,[float]$r){
  $p=New-Object Drawing.Drawing2D.GraphicsPath; $d=2*$r
  $p.AddArc($x,$y,$d,$d,180,90); $p.AddArc($x+$w-$d,$y,$d,$d,270,90)
  $p.AddArc($x+$w-$d,$y+$h-$d,$d,$d,0,90); $p.AddArc($x,$y+$h-$d,$d,$d,90,90); $p.CloseFigure(); $p
}
function Draw-Ring($g,[float]$cx,[float]$cy,[float]$r,[float]$w,[double]$pct,[Drawing.Color]$color){
  $rect=New-Object Drawing.RectangleF(($cx-$r),($cy-$r),(2*$r),(2*$r))
  $track=New-Object Drawing.Pen([Drawing.Color]::FromArgb(60,$color),$w); $g.DrawEllipse($track,$rect); $track.Dispose()
  $p=[Math]::Max(0,[Math]::Min(100,$pct))
  if($p -gt 0){
    $pen=New-Object Drawing.Pen($color,$w); $pen.StartCap='Round'; $pen.EndCap='Round'
    $g.DrawArc($pen,$rect,[float]-90,[float]([Math]::Max(1,360*$p/100))); $pen.Dispose()
  }
}

# --- Tepsi simgesi: koyu yuvarlak kare, dış halka 5 saat, iç halka haftalık ---
function New-TrayBitmap([int]$n,$u,[bool]$bad,[Drawing.Color]$mainColor,[Drawing.Color]$weekColor){
  $bmp=New-Object Drawing.Bitmap($n,$n); $g=[Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode='AntiAlias'; $g.Clear([Drawing.Color]::Transparent)
  $s=$n/32.0; $c=$n/2.0
  $path=New-RoundPath 0 0 $n $n (7*$s); $b=New-Object Drawing.SolidBrush($C_bg); $g.FillPath($b,$path); $b.Dispose(); $path.Dispose()
  $p5=0;$pw=0; if($u){$p5=Get-Pct $u.five_hour;$pw=Get-Pct $u.seven_day}
  $c5=if($bad){$C_gray}else{Get-RingColor $p5 $mainColor}; $cw=if($bad){$C_gray}else{Get-RingColor $pw $weekColor}
  Draw-Ring $g $c $c (11.5*$s) (4*$s) $p5 $c5
  Draw-Ring $g $c $c (5.5*$s) (3.5*$s) $pw $cw
  $g.Dispose(); $bmp
}

# --- Açılır panel ---
$PW=340; $PH=208
function Draw-Panel($g,[double]$S,$st){
  $u=$st.usage
  $g.SmoothingMode='AntiAlias'; $g.TextRenderingHint='AntiAlias'; $g.Clear($C_bg)
  $white=New-Object Drawing.SolidBrush([Drawing.Color]::White); $sub=New-Object Drawing.SolidBrush($C_sub)
  $g.DrawString($st.title,$F_title,$white,[float](18*$S),[float](14*$S))
  if($st.err){ $rt=$(if($st.updated){'{0:HH:mm} · güncellenemedi  ↻' -f $st.updated}else{'Güncellenemedi  ↻'}); $rb=New-Object Drawing.SolidBrush($C_orange) } elseif($st.updated){ $rt=($st.statusFmt -f $st.updated)+'  ↻'; $rb=$sub } else { $rt='Yükleniyor…'; $rb=$sub }
  $sz=$g.MeasureString($rt,$F_small); $g.DrawString($rt,$F_small,$rb,[float](($PW-18)*$S-$sz.Width),[float](17*$S))
  $p5=0;$pw=0; if($u){$p5=Get-Pct $u.five_hour;$pw=Get-Pct $u.seven_day}
  $c5=Get-RingColor $p5 $st.mainColor; $cw=Get-RingColor $pw $st.weekColor
  $cx=[float](80*$S); $cy=[float](118*$S)
  Draw-Ring $g $cx $cy ([float](52*$S)) ([float](14*$S)) $p5 $c5
  Draw-Ring $g $cx $cy ([float](34*$S)) ([float](12*$S)) $pw $cw
  $rows=@(
    @{y=54;  c=$c5;           l='5 saat';   p=$p5; r=$(if($u -and $u.five_hour.resets_at){'{0} · {1}' -f (Fmt-Reset $u.five_hour.resets_at),(Fmt-Left $u.five_hour.resets_at)}else{''})},
    @{y=124; c=$cw;           l='Haftalık'; p=$pw; r=$(if($u -and $u.seven_day.resets_at){'{0} · {1}' -f (Fmt-Reset $u.seven_day.resets_at),(Fmt-Left $u.seven_day.resets_at)}else{''})}
  )
  foreach($row in $rows){
    $x=158; $y=$row.y
    $db=New-Object Drawing.SolidBrush($row.c); $g.FillEllipse($db,[float]($x*$S),[float](($y+5)*$S),[float](8*$S),[float](8*$S)); $db.Dispose()
    $g.DrawString($row.l,$F_label,$sub,[float](($x+13)*$S),[float]($y*$S))
    $g.DrawString(('{0}%' -f [Math]::Round($row.p)),$F_big,$white,[float](($x-4)*$S),[float](($y+14)*$S))
    $g.DrawString($row.r,$F_small,$sub,[float]($x*$S),[float](($y+52)*$S))
  }
  $white.Dispose(); $sub.Dispose()
}

$claudeState=@{ name='Claude'; title='Claude kullanımı'; mainColor=$C_claude; weekColor=$C_claudeLt; statusFmt='{0:HH:mm}';           usage=$null; err=''; updated=$null; iconHandle=[IntPtr]::Zero; lastHide=[DateTime]::MinValue; fetch={ Get-Usage } }
$codexState =@{ name='Codex';  title='Codex kullanımı';  mainColor=$C_codex;  weekColor=$C_codexLt;  statusFmt='{0:HH:mm} itibarıyla'; usage=$null; err=''; updated=$null; iconHandle=[IntPtr]::Zero; lastHide=[DateTime]::MinValue; fetch={ Get-CodexUsage } }

if($Preview){
  $sample=[pscustomobject]@{
    five_hour=[pscustomobject]@{utilization=38.0;resets_at=[DateTimeOffset]::Now.AddMinutes(142).ToString('o')}
    seven_day=[pscustomobject]@{utilization=19.0;resets_at=[DateTimeOffset]::Now.AddHours(88).ToString('o')}
  }
  try{ $cx=Get-CodexUsage }catch{ $cx=$null; "Codex okunamadı: $($_.Exception.Message)" }
  $claudeState.usage=$sample; $claudeState.updated=Get-Date
  $codexState.usage=$cx; if($cx){$codexState.updated=$cx.asof; "Codex: 5s {0}% · hafta {1}% · {2:HH:mm} itibarıyla" -f $cx.five_hour.utilization,$cx.seven_day.utilization,$cx.asof}
  $S=2
  foreach($pair in @(@($claudeState,$Preview),@($codexState,($Preview -replace '\.png$','-codex.png')))){
    $bmp=New-Object Drawing.Bitmap([int]($PW*$S),[int]($PH*$S)); $bmp.SetResolution(192,192)
    $g=[Drawing.Graphics]::FromImage($bmp); Draw-Panel $g $S $pair[0]; $g.Dispose(); $bmp.Save($pair[1]); $bmp.Dispose()
  }
  $sheet=New-Object Drawing.Bitmap(300,110); $g=[Drawing.Graphics]::FromImage($sheet); $g.Clear([Drawing.Color]::FromArgb(32,32,32)); $g.InterpolationMode='NearestNeighbor'
  $x=10; foreach($case in @(@{u=$sample;b=$false;m=$C_claude;c=$C_claudeLt},@{u=$cx;b=$false;m=$C_codex;c=$C_codexLt},@{u=$sample;b=$true;m=$C_claude;c=$C_claudeLt})){
    $i64=New-TrayBitmap 64 $case.u $case.b $case.m $case.c; $g.DrawImage($i64,$x,10,64,64); $i64.Dispose()
    $i16=New-TrayBitmap 16 $case.u $case.b $case.m $case.c; $g.DrawImage($i16,$x,80,16,16); $i16.Dispose(); $x+=95 }
  $g.Dispose(); $sheet.Save(($Preview -replace '\.png$','-icon.png')); $sheet.Dispose(); exit
}

if($IconFile){ # exe simgesi: çok boyutlu .ico (PNG girişli)
  $u=[pscustomobject]@{five_hour=@{utilization=70.0};seven_day=@{utilization=45.0}}
  $imgs=@(foreach($n in 16,20,24,32,48,64,256){ $b=New-TrayBitmap $n $u $false $C_claude $C_claudeLt; $ms=New-Object IO.MemoryStream; $b.Save($ms,[Drawing.Imaging.ImageFormat]::Png); $b.Dispose(); @{n=$n;d=$ms.ToArray()} })
  $w=New-Object IO.BinaryWriter([IO.File]::Create($IconFile))
  $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$imgs.Count); $off=6+16*$imgs.Count
  foreach($i in $imgs){ $w.Write([byte]($i.n%256)); $w.Write([byte]($i.n%256)); $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$i.d.Length); $w.Write([uint32]$off); $off+=$i.d.Length }
  foreach($i in $imgs){ $w.Write([byte[]]$i.d) }
  $w.Close(); exit
}

$mutex=New-Object Threading.Mutex($false,'ClaudeLimitTray.SingleInstance'); if(!$mutex.WaitOne(0)){exit}
[void][CLT.Native]::SetProcessDPIAware()
[Windows.Forms.Application]::EnableVisualStyles()
$tmpG=[Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $S=$tmpG.DpiX/96.0; $tmpG.Dispose()

function Update-Icon($st){
  $n=[Math]::Max(16,[Windows.Forms.SystemInformation]::SmallIconSize.Width)
  $bmp=New-TrayBitmap $n $st.usage ([bool]$st.err) $st.mainColor $st.weekColor; $h=$bmp.GetHicon(); $bmp.Dispose()
  $old=$st.iconHandle; $st.ni.Icon=[Drawing.Icon]::FromHandle($h); $st.iconHandle=$h
  if($old -ne [IntPtr]::Zero){[void][CLT.Native]::DestroyIcon($old)}
}
function Poll($st){
  try{
    $u=& $st.fetch; $st.usage=$u; $st.err=''
    $st.updated=if($u.asof){$u.asof}else{Get-Date}
    $st.ni.Text=('{0}: 5 saat %{1} · Haftalık %{2}' -f $st.name,[Math]::Round((Get-Pct $u.five_hour)),[Math]::Round((Get-Pct $u.seven_day)))
  }catch{
    $st.err=$_.Exception.Message
    $st.ni.Text=($st.name+': '+$st.err).Substring(0,[Math]::Min(63,($st.name+': '+$st.err).Length))
  }
  Update-Icon $st; $st.form.Invalidate()
}
function Show-Panel($st){
  $form=$st.form
  if($form.Visible){ $form.Hide(); return }
  if(([DateTime]::Now-$st.lastHide).TotalMilliseconds -lt 300){ return }
  foreach($o in $states){ if($o -ne $st -and $o.form.Visible){ $o.form.Hide() } }
  $wa=[Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position).WorkingArea; $m=[int](12*$S)
  $y=if([Windows.Forms.Cursor]::Position.Y -lt $wa.Top+$wa.Height/2){$wa.Top+$m}else{$wa.Bottom-$form.Height-$m}
  $form.Location=New-Object Drawing.Point(($wa.Right-$form.Width-$m),$y)
  $form.Show(); $form.Activate(); $form.Invalidate()
}

if(!$ExePath){$ExePath=Join-Path $PSScriptRoot 'ClaudeLimitTray.exe'}
$startupPath=[Environment]::GetFolderPath('Startup');$lnk=Join-Path $startupPath 'ClaudeLimitTray.lnk'
$codexDir=if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}
$states=@($claudeState); if(Test-Path (Join-Path $codexDir 'sessions')){ $states=@($codexState)+$states }
foreach($st in $states){
  $form=New-Object Windows.Forms.Form; $form.Tag=$st; $st.form=$form
  $form.FormBorderStyle='None'; $form.ShowInTaskbar=$false; $form.TopMost=$true; $form.StartPosition='Manual'
  $form.BackColor=$C_bg; $form.ClientSize=New-Object Drawing.Size([int]($PW*$S),[int]($PH*$S))
  $form.GetType().GetProperty('DoubleBuffered',[Reflection.BindingFlags]'Instance,NonPublic').SetValue($form,$true,$null)
  $form.add_HandleCreated({ $v=2; [void][CLT.Native]::DwmSetWindowAttribute($this.Handle,33,[ref]$v,4); $d=1; [void][CLT.Native]::DwmSetWindowAttribute($this.Handle,20,[ref]$d,4) })
  $form.add_Paint({ Draw-Panel $_.Graphics $S $this.Tag })
  $form.add_Deactivate({ $this.Hide(); $this.Tag.lastHide=[DateTime]::Now })
  $form.add_KeyDown({ if($_.KeyCode -eq 'Escape'){ $this.Hide() } })
  $form.add_MouseClick({ if($_.Y -lt 44*$S -and $_.X -gt ($PW-130)*$S){ Poll $this.Tag } })

  $ni=New-Object Windows.Forms.NotifyIcon; $st.ni=$ni; $ni.Visible=$true
  $menu=New-Object Windows.Forms.ContextMenuStrip
  $mRefresh=$menu.Items.Add('Yenile'); $mRefresh.Tag=$st; $mRefresh.add_Click({ Poll $this.Tag })
  $mDetail=$menu.Items.Add('Detay');  $mDetail.Tag=$st;  $mDetail.add_Click({ Show-Panel $this.Tag })
  $mStart=$menu.Items.Add('Başlangıçta çalıştır'); $mStart.CheckOnClick=$true; $mStart.Checked=Test-Path $lnk
  $mStart.add_Click({ $w=New-Object -ComObject WScript.Shell; if($this.Checked){$s=$w.CreateShortcut($lnk);$s.TargetPath=$ExePath;$s.WorkingDirectory=Split-Path $ExePath;$s.Save()}elseif(Test-Path $lnk){Remove-Item -LiteralPath $lnk -Force} })
  $mQuit=$menu.Items.Add('Çıkış'); $mQuit.add_Click({ foreach($o in $states){ $o.ni.Visible=$false; $o.ni.Dispose() }; [Windows.Forms.Application]::Exit() })
  $menu.add_Opening({ $this.Items[2].Checked=Test-Path $lnk })
  $ni.ContextMenuStrip=$menu
  $ni.Tag=$st; $ni.add_MouseClick({ if($_.Button -eq [Windows.Forms.MouseButtons]::Left){ Show-Panel $this.Tag } })
}

# Claude: 5 dakikada bir (ağ isteği). Codex: dakikada bir (yalnızca yerel dosya okur).
$timer=New-Object Windows.Forms.Timer;$timer.Interval=300000;$timer.add_Tick({Poll $claudeState})
$timerCx=New-Object Windows.Forms.Timer;$timerCx.Interval=60000;$timerCx.add_Tick({Poll $codexState})
Poll $claudeState; $timer.Start(); if($states -contains $codexState){ Poll $codexState; $timerCx.Start() }
[Windows.Forms.Application]::Run();$mutex.ReleaseMutex();$mutex.Dispose()
