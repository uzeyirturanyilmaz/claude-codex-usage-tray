# Instructions for AI agents

This repo is a Windows system-tray app (PowerShell 5.1 + WinForms) that shows Claude and Codex usage limits.
When the user asks you to install it ("bunu kur", "install this"), do exactly this:

1. Confirm the OS is Windows. If not, stop and say it is Windows-only.
2. Clone to the user's home folder unless they name another folder:
   `git clone https://github.com/uzeyirturanyilmaz/claude-codex-usage-tray.git "$HOME\ClaudeLimitTray"`
   If that folder already exists and is this repo, run `git -C "$HOME\ClaudeLimitTray" pull` instead.
3. Run the installer:
   `powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\ClaudeLimitTray\install.ps1"`
   Add `-NoStartup` only if the user does not want it to start with Windows.
4. Read the installer output and report it to the user:
   - `[ok]` lines and the test lines (`5 saat: …%`, `Haftalık: …%`) mean success.
   - If the Claude credentials file is missing, tell the user to install Claude Code and log in with `claude` once, then rerun step 3.
   - If the test fails (401 or "Rate limited"), tell the user to open `claude` in a terminal and type `/exit`, wait a few minutes, then rerun step 3. Do not retry in a loop: each retry hits the token endpoint.
5. Tell the user the icon may be hidden under the `^` arrow in the taskbar.

Rules:
- Never print, log, copy, or send the contents of `~\.claude\.credentials.json` or `~\.codex\auth.json`.
- Do not edit the user's credential files yourself; only the app does that, the same way Claude Code does.
- To uninstall: `powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\ClaudeLimitTray\uninstall.ps1"`, then delete the folder if the user wants.

Development notes:
- `ClaudeLimitTray.ps1 -Once` prints current Claude usage and exits.
- `ClaudeLimitTray.ps1 -Preview <file.png>` renders the panels and icons to PNG with sample Claude data (no network); use it to check visual changes.
- Keep `.ps1` files saved as UTF-8 **with BOM** (Windows PowerShell 5.1 needs it for Turkish characters).
- `install.ps1` compiles `Launcher.cs` into `ClaudeLimitTray.exe` with `ClaudeLimitTray.ps1` embedded: rerun it after editing the script.
- `ClaudeLimitTray.ps1 -IconFile app.ico` regenerates the exe icon.
