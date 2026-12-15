---
name: claude-desktop-accounts
description: Run two or more Claude Desktop windows on Windows, each signed in to a different Claude account (for example work and personal), with its own Code tab session list, its own name, icon and taskbar group. Use whenever the user wants a second Claude Desktop account or window, "Claude for work and Claude for personal", separate shortcuts or icons for them, their Code sessions missing from the second window, sign-in or a connector's OAuth link that opens the wrong window, MCP servers or desktop extensions missing from one window or copying them across, which Chrome profile each window's Claude in Chrome should use, or wants this set up again on a new computer. Windows only; covers the Microsoft Store and direct-download installs.
---

<!--
  SKILL.md -- claude-desktop-accounts
  Author:  Jibril Sulaiman (with Claude Code)
  Date:    2026-12-10
  What:    A second (third...) Claude Desktop window with its own account, sessions and icon.
  Why:     The common advice (a shortcut with --user-data-dir to %LOCALAPPDATA%\AnthropicClaude)
           doesn't fit the Store install, Google sign-in lands in the wrong window, and the
           Code session list doesn't follow. Each fix below was found the hard way.
-->

# Claude Desktop: one window per account (Windows)

Claude Desktop is an Electron app. Started with `--user-data-dir=<folder>` it keeps its
login, settings and Code tab session list in that folder, so a second folder means a
second, fully separate window that can sign in to another account. Everything here
builds on that one switch.

Scripts (PowerShell 5.1, no installs needed):

| Script | Does |
|---|---|
| [`scripts/New-ClaudeWindow.ps1`](scripts/New-ClaudeWindow.ps1) | Makes a named Desktop + Start menu shortcut. With `-DataDir`: a separate window with a color-swapped icon and its own taskbar group (compiles [`scripts/launcher.cs`](scripts/launcher.cs)). With `-Main`: a named shortcut for the main window, original icon. |
| [`scripts/Copy-ClaudeSessions.ps1`](scripts/Copy-ClaudeSessions.ps1) | Lists which accounts' Code sessions each window holds, and with `-Copy` copies the separate window's account's sessions over from the main window. |
| [`scripts/sync_mcp.py`](scripts/sync_mcp.py) | Lists and copies local MCP servers (desktop extensions and hand-added servers) between windows. Python 3, standard library only. |

## Check for updates first

Before the first use of this skill each day, run its update check from this skill's folder
(`py` or `python3` if `python` isn't found):

```
python scripts/check_updates.py
```

It compares this folder with its GitHub copy, [`carljibrilsulaimanii/claude-desktop-multiple-accounts-windows`, folder `claude-desktop-accounts`](https://github.com/carljibrilsulaimanii/claude-desktop-multiple-accounts-windows/tree/main/claude-desktop-accounts), at most once a day
(later runs repeat that day's result), and prints one line. Act on its first words:

| It says | Do |
|---|---|
| `UP TO DATE`, `CHECKED TODAY` | Carry on. |
| `UPDATE AVAILABLE` | Tell the person what changed. With their yes, run `python scripts/check_updates.py --update`: it backs the folder up to `~/.claude/skill-backups`, copies in GitHub's changed and new files, and keeps personal files. If they keep a customised copy of this skill, merge the changes by hand instead. |
| `LOCAL CHANGES`, `DIFFERENT` | This copy has changes GitHub doesn't. Say so; if the person maintains the repo, offer to push them. |
| `CANNOT CHECK` | Say the skill may not be current, then carry on. |

No Python: compare the folder with the GitHub link above by hand.

## 1. Ask, then check the install

Ask first: **"Are you setting this up on this same computer, or on a new computer?"**
- **Same computer:** check what already exists before making anything:
  `%USERPROFILE%\ClaudeProfiles\*\profile.ini` lists the windows already made. Rerun
  step 2 only for a missing or broken window; reuse its existing data folder so its
  sign-in and sessions stay.
- **New computer:** if the old one had separate windows and was backed up, restore
  their data folders first, then follow step 7.

Then ask which account each window is for and what to call them (for example `Claude W`
for work, `Claude P` for personal). Then:

```powershell
Get-AppxPackage -Name Claude | Select-Object Name, Version, InstallLocation
```

- **A result** means the Microsoft Store (MSIX) install. There is no
  `%LOCALAPPDATA%\AnthropicClaude`. Launch through the app execution alias
  `%LOCALAPPDATA%\Microsoft\WindowsApps\claude-desktop.exe`, which passes arguments
  through and survives updates. The main window's data is in
  `%LOCALAPPDATA%\Claude-Data\claude_<id>`.
- **No result** means the direct download: `%LOCALAPPDATA%\AnthropicClaude\claude.exe`,
  data in `%APPDATA%\Claude`.

The scripts detect both.

## 2. Make the windows

Put the separate window's data folder outside AppData, e.g. `%USERPROFILE%\Claude-Personal`.

**Run the scripts from a normal PowerShell window, or the Terminal panel's
`run_in_terminal`, not from Claude's own Bash/PowerShell tool.** A Store-installed
Claude redirects AppData writes from its child processes into a private copy, so
Start menu shortcuts written that way may be invisible to Windows.

```powershell
.\scripts\New-ClaudeWindow.ps1 -Name "Claude P" -DataDir "$env:USERPROFILE\Claude-Personal"
.\scripts\New-ClaudeWindow.ps1 -Name "Claude W" -Main
```

Each prints its shortcuts and files. Read `%USERPROFILE%\ClaudeProfiles\<slug>\icon-preview.png`
to check the icon. **Swapped** means the tile color and the starburst color trade places
(white tile, orange burst). It is not a color invert: the user rejected an invert.

## 3. Sign in to the separate window

Open its shortcut. **Use "Continue with email" and type the code from the email.**
Google sign-in finishes through a `claude://` link, and Windows always hands that link
to the main window, never the separate one, whichever is open. Quitting the main window
doesn't help either. Fallbacks that also fail: right-click "Open Claude" → Copy link
address (it's a button, the clipboard stays empty), then pass the link to the exe.

If the browser shows **"Use verification code to continue"** with a 6-digit code, click
**Copy code** and paste it into the separate window. Never click **Sign in here instead**.

### Every `claude://` link opens the main window

This can't be changed: the Store app's own link registration wins over anything set in the
registry (tested: a user-level `claude` handler never runs). Tell the user what each case
needs instead:

| Link | What to do |
|---|---|
| Sign-in | Verification code or email code, as above |
| A connector's sign-in that ends on **"Connected. Taking you back to the desktop app"** | Nothing. The connection is saved on the claude.ai account and the separate window picks it up by itself; the link only brings a window to the front. Close the tab and switch to the separate window. If the connector doesn't show up, quit and reopen that window. |
| A connector's sign-in that ends on **"One last check" → "Connect and open desktop app"** (e.g. Square) | This link is how the desktop app *finishes* the sign-in, so the main window gets it and the separate window's connector never connects. Connect it on the website instead: in a browser signed in to the separate window's account, open `claude.ai/settings/connectors`, add the connector and sign in there. It's saved on the account and appears in the separate window (quit and reopen it if not). Claude in Chrome can't open claude.ai Settings pages, so the user does this. |
| Anything else that opens a page in the app | Switch to the separate window and open the same place there |

One check before a connector's sign-in: the browser's claude.ai session must be signed in
to the same account as the separate window, or the connector lands on the other account.

## 4. Move the Code sessions over

The main window may hold sessions for several accounts (one folder per account under
`claude-code-sessions`). The separate window starts empty. In the separate window, the
other window's sessions show up only through Remote Control, labelled disconnected.

```powershell
.\scripts\Copy-ClaudeSessions.ps1 -To "$env:USERPROFILE\Claude-Personal"          # look
.\scripts\Copy-ClaudeSessions.ps1 -To "$env:USERPROFILE\Claude-Personal" -Copy    # copy
```

Then restart the separate window. Tell the user:
- It's a copy, and transcripts are shared, so a session works in either window. **Don't
  run the same session in both at once.**
- New sessions stay in the window they started in.
- Sessions running during the copy lose whatever was said after it when opened in the
  other window.
- If the main window should now be the other account, sign out there and sign in with
  that account. Its sessions are already in its folder.

### Local MCP servers

Each window has its own **desktop extensions** (`Claude Extensions\<id>`, its file in
`Claude Extensions Settings`, and a row in `extensions-installations.json`) and its own
**hand-added servers** (`mcpServers` in `claude_desktop_config.json`). A new window starts
with none of them. Claude Code's servers in `~/.claude.json` are shared by every window.

```powershell
python scripts\sync_mcp.py --to "$env:USERPROFILE\Claude-Personal"                         # list
python scripts\sync_mcp.py --to "$env:USERPROFILE\Claude-Personal" --copy --only linkedin  # copy one
```

`--from` copies the other way; `--all` takes everything; `--replace` refreshes a server the
target already has. Ask which servers belong in which window first: a work server may carry
the work account's keys (the list names its environment variables, never their values).

What it handles:
- **Close the target window first** (system tray too). It keeps these files in memory and
  writes them back, so the script refuses while it's open. The window this chat runs in is
  usually the target: give the person the command to run after quitting it.
- An extension's `.venv` and `.claude-desktop-uv-runtime` are left out: they point at the
  source window's own Python. The target window builds its own the first time the extension
  starts, which can take a few minutes.
- Settings saved as `__encrypted__:` can only be read by the window that saved them. Those
  are dropped and the extension is copied switched off: re-enter them in **Settings >
  Extensions**, then turn it on.
- A half-copied extension (folder but no settings file or install row) shows as
  `incomplete` and is repaired by the copy. Changed files are backed up first.

## 5. Taskbar

Windows can't pin to the taskbar from a script, and computer use can't right-click the
shell. The user pins each shortcut: Start → type the name → right-click → **Pin to taskbar**.

What shows on the taskbar:
- **Pinned separate window:** its running window groups under the pin and shows the pin's
  icon. The launcher gives the window and its shortcuts the same AppUserModelID.
- **Unpinned separate window:** gets its own taskbar button, but Windows draws the
  Store app's icon on it. Pinning fixes that.
- **Already pinned before an icon change:** unpin and pin again. Pins keep the old picture.
- **Desktop icon still old:** press F5. The script writes a new `.ico` name every run to
  get past Windows' icon cache.

## 6. Pair each window with one Chrome profile

Claude in Chrome connects a window to a Chrome profile that has the extension installed and
open. Pair them the same way as the accounts (work window ↔ work Chrome profile, personal
window ↔ personal Chrome profile) and **never cross them**: don't select, switch to, or ask
the user to connect the other account's profile, even when it's the only one available.
If the right profile isn't connected, say so and wait. Save the pairing as a standing rule
the first time.

To tell which profile is which:
1. List the Chrome profiles and whether each has the extension
   (`fcoeoabgfenejglbffodgkkbkcdhcgfn`):
   ```powershell
   $b = "$env:LOCALAPPDATA\Google\Chrome\User Data"
   (Get-Content "$b\Local State" -Raw | ConvertFrom-Json).profile.info_cache.PSObject.Properties |
     ForEach-Object { "{0,-10} {1,-25} {2,-35} ext={3}" -f $_.Name, $_.Value.name, $_.Value.user_name,
       (Test-Path "$b\$($_.Name)\Extensions\fcoeoabgfenejglbffodgkkbkcdhcgfn") }
   ```
2. `list_connected_browsers` shows connected browsers only by a generic name
   ("Browser 1"). To see which profile one is, open `myaccount.google.com` in it,
   read the email at the top, and close the tab.
3. "Open the tab group" means `tabs_context_mcp` with `createIfEmpty: true`. It opens a
   new window in the connected profile with Claude's tab group; a screenshot confirms
   which profile it landed in (the avatar at the top right).

## 7. New computer

Back up the separate window's `claude-code-sessions` folder along with the main window's.
On the new computer: install Claude, restore the folders, then rerun step 2 (the launcher
is compiled on the machine, so don't copy the exe) and sign in again (step 3). Reinstall
or copy the desktop extensions with `sync_mcp.py` (step 4): an extension's Python
environment doesn't survive a move.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Sign-in opens the main window | `claude://` callback goes to the registered app | Email or verification code (step 3) |
| A connector's "Connected" page opens the main window | Every `claude://` link does | Nothing is lost: switch to the separate window (step 3) |
| "Unable to move the cache: Access is denied" in the terminal | A second launch with a data folder that's already open; it hands off and exits | Harmless |
| Sessions missing in the separate window | Session list is per data folder | Step 4, then restart that window |
| Desktop extensions (e.g. a LinkedIn server) missing in the separate window | Extensions are installed per data folder | `sync_mcp.py` (step 4, Local MCP servers), with that window closed |
| A copied extension fails to start | Its `.venv` was copied and points at the other window's Python | Copy it again with `sync_mcp.py --replace`; it leaves the `.venv` out |
| Separate window's taskbar button is the normal Claude icon | Window not pinned | Pin the shortcut (step 5) |
| Shortcut in Start menu doesn't appear | Written from inside Claude's sandboxed shell | Rerun step 2 from a normal PowerShell |
| Claude in Chrome acts in the other account's Chrome | The wrong profile is connected | Identify it (step 6); connect only the matching profile |

## Limits

- Electron allows one process per data folder. Two windows on one folder aren't possible.
- Window title bars are drawn by Claude, so there's no title-bar icon to change.
- The launcher re-applies the icon for about 8 minutes after each launch, then exits.
  If Claude resets the icon after that, relaunch the shortcut.
