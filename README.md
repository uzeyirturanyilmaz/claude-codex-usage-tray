# claude-codex-usage-tray

Windows sistem tepsisinde **Claude** ve **Codex** kullanım limitlerini Apple tarzı halkalarla gösterir.

- **Dış halka:** 5 saatlik limit · **İç halka:** haftalık limit
- Claude turuncu, Codex mavi; bir limit %80'i geçince halka kırmızıya döner
- Sol tık: ayrıntı paneli (yüzdeler, sıfırlanma saati, kalan süre) · Sağ tık: Yenile, Detay, Başlangıçta çalıştır, Çıkış

![Claude paneli](docs/panel-claude.png)
![Codex paneli](docs/panel-codex.png)

## Kurulum

Gereksinimler: Windows 10/11, Windows PowerShell 5.1 (yerleşik), giriş yapılmış [Claude Code](https://claude.com/claude-code) (Pro/Max abonesi). Codex isteğe bağlıdır.

```powershell
git clone https://github.com/uzeyirturanyilmaz/claude-codex-usage-tray.git "$HOME\ClaudeLimitTray"
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\ClaudeLimitTray\install.ps1"
```

`install.ps1` `ClaudeLimitTray.exe`'yi derler (ek araç gerekmez), limitleri bir kez ekrana yazarak test eder, Başlat menüsüne ve Windows açılışına ekler, uygulamayı başlatır. Sonradan Başlat menüsünden **Claude Limit Tray** ile açabilir, otomatik başlamayı Ayarlar > Uygulamalar > Başlangıç'tan yönetebilirsiniz. Başlangıca eklemek istemezseniz `-NoStartup` verin.

Kaldırmak için:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\ClaudeLimitTray\uninstall.ps1"
```

## Nasıl çalışır

- **Claude:** `~\.claude\.credentials.json` içindeki Claude Code giriş anahtarıyla `https://api.anthropic.com/api/oauth/usage` adresinden 5 dakikada bir okur. Anahtarın süresi dolduysa Claude Code'un yaptığı gibi yeniler ve aynı dosyaya geri yazar. Bu uç nokta resmi olarak belgelenmemiştir; Anthropic değiştirirse çalışmayı bırakabilir.
- **Codex:** `~\.codex\sessions` içindeki son kayıttan okur (ağ isteği yok). Değerler Codex'in en son kullanıldığı ana aittir; panelde "… itibarıyla" diye gösterilir.
- Giriş anahtarları hiçbir yere yazdırılmaz veya gönderilmez (yalnızca Anthropic'e).

## Sorun giderme

- **Claude simgesi gri / "Bağlantı yok":** Bir terminalde `claude` açıp `/exit` yazın; Claude Code anahtarı yeniler.
- **Rate limited hatası:** Anahtar yenileme kısa sürede çok denendi; birkaç dakika bekleyin.
- **Simge görünmüyor:** Görev çubuğundaki `^` okunun altına bakın, simgeyi dışarı sürükleyin.
- **Test:** `powershell -NoProfile -ExecutionPolicy Bypass -File ClaudeLimitTray.ps1 -Once`
