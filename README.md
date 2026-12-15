<!--
  README.md -- claude-desktop-multiple-accounts-windows
  Author:  Jibril Sulaiman (with Claude Code)
  Date:    2026-12-10
  What:    Run Claude Desktop for two accounts (work and personal) side by side on Windows,
           each with its own Code sessions, name, icon and taskbar button, plus the Claude
           Code skill that sets it up.
  Why:     The usual --user-data-dir shortcut tip doesn't fit the Microsoft Store install,
           Google sign-in lands in the wrong window, and Code sessions don't follow.
-->

# Claude Desktop with two accounts on Windows

Run two Claude Desktop windows at once, for example **Claude W** for a work account and
**Claude P** for a personal one. Each window has its own sign-in, its own Code tab
session list, and its own icon and taskbar button, so you can tell them apart. The
[`claude-desktop-accounts`](claude-desktop-accounts/SKILL.md) skill in this repo lets
Claude Code do the setup for you.

![Claude W keeps the normal icon; Claude P gets the same icon with its colors swapped.](claude-desktop-accounts/icons-example.png)

## Why it exists

Claude Desktop signs in to one account at a time. Switching means signing out and back
in, and the Code tab's sessions follow the window, not the account. Here's what goes
wrong with the usual workaround, a second shortcut with `--user-data-dir`:

1. **The Store install has no `Claude.exe` to point at.** Guides use
   `%LOCALAPPDATA%\AnthropicClaude\Claude.exe`. That only exists for the direct download.
   The Microsoft Store version lives in `C:\Program Files\WindowsApps`, which shortcuts
   can't target. It does have an app execution alias, `claude-desktop.exe`, that passes
   arguments through.
2. **Google sign-in lands in the wrong window.** Google sign-in finishes through a
   `claude://` link. Windows hands that link to the main Claude window every time, so the
   second window never finishes signing in. Email sign-in with a code works.
3. **Your Code sessions don't follow.** Each window keeps its own list of Code tab
   sessions in its data folder, filed by account. The second window starts empty, and the
   first window's sessions only show up there as "Remote Control disconnected".
4. **Both windows look the same.** Same name, same icon, one taskbar group. Windows draws
   a Store app's own icon on its taskbar buttons, so changing a shortcut's icon isn't
   enough.

This repo fixes each one: a launcher that uses the alias, email sign-in, a script that
copies an account's session list across, and a launcher that gives the second window its
own taskbar identity so it groups under its own pinned icon.

## How it works

```
Claude W shortcut ──► claude-desktop.exe                     ──► main data folder   (work account)
Claude P shortcut ──► claude-p.exe ─► claude-desktop.exe
                                       --user-data-dir=...   ──► Claude-Personal    (personal account)
                         │
                         └─ finds the new window, sets its icon and AppUserModelID
                            (the same ID as the Claude P shortcut, so a pinned
                            Claude P groups it and shows the swapped icon)
```

Chat transcripts live in `%USERPROFILE%\.claude\projects`, which both windows read. Only
the sidebar list of sessions is per window, and that list is what the copy script moves.

## What's in this repo

| Path | What it is |
|---|---|
| [`claude-desktop-accounts/`](claude-desktop-accounts/) | The Claude Code skill: [`SKILL.md`](claude-desktop-accounts/SKILL.md) and its scripts. Copy the folder to `%USERPROFILE%\.claude\skills\`. |
| [`claude-desktop-accounts/scripts/`](claude-desktop-accounts/scripts/) | `New-ClaudeWindow.ps1` (shortcuts, icons, launcher), `launcher.cs` (compiled on your PC), `Copy-ClaudeSessions.ps1` (session list) |

## Table of contents

- [Prerequisites and dependencies](#prerequisites-and-dependencies)
- [Step 1: Check how Claude is installed](#step-1-check-how-claude-is-installed)
- [Step 2: Get the scripts](#step-2-get-the-scripts)
- [Step 3: Make the shortcuts](#step-3-make-the-shortcuts)
- [Step 4: Sign in to the second window](#step-4-sign-in-to-the-second-window)
- [Step 5: Copy your Code sessions across](#step-5-copy-your-code-sessions-across)
- [Step 6: Switch the main window's account (if needed)](#step-6-switch-the-main-windows-account-if-needed)
- [Step 7: Pin both to the taskbar](#step-7-pin-both-to-the-taskbar)
- [Copy local MCP servers to the second window](#copy-local-mcp-servers-to-the-second-window)
- [Links that open the wrong window](#links-that-open-the-wrong-window)
- [Keep each window to its own Chrome profile](#keep-each-window-to-its-own-chrome-profile)
- [Moving to a new computer](#moving-to-a-new-computer)
- [Troubleshooting](#troubleshooting)

## Prerequisites and dependencies

**Accounts**

| What | Plan | Why | Check it's ready |
|---|---|---|---|
| Two Claude accounts | Any plan; the Code tab needs a plan that includes Claude Code | One per window | You can sign in to each at claude.ai |
| Email access for the second account | | Sign-in code for the second window (step 4) | You can open that inbox |

**Tools** (all built into Windows 10/11)

| What | Version | Why | Check it's ready |
|---|---|---|---|
| Claude Desktop | Store or direct download | The app itself | Opens and signs in |
| Windows PowerShell | 5.1 | Runs the scripts | `$PSVersionTable.PSVersion` |
| Python | 3.8 or later | Copies MCP servers between windows (`sync_mcp.py`) and checks the skill for updates | `python --version` (or `py --version`) |
| .NET Framework C# compiler | 4.x, ships with Windows | Builds the small launcher in step 3 | `Test-Path $env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe` returns `True` |
| Script permission | | PowerShell may block downloaded scripts | If a script won't run: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |

**Claude Code (optional)**

| What | Why | Can't do | Check it's ready |
|---|---|---|---|
| Claude Code (the desktop app's Code tab or the CLI) with the [`claude-desktop-accounts`](claude-desktop-accounts/SKILL.md) skill | Runs steps 1–5 for you and explains the results | Can't pin to the taskbar or type your sign-in code; you do those | Ask Claude "set up a second Claude Desktop account" and it loads the skill |

Everything here also works by hand without Claude.

## Step 1: Check how Claude is installed

About 1 minute.

**1a.** In PowerShell:

```powershell
Get-AppxPackage -Name Claude | Select-Object Name, Version, InstallLocation
```

| You see | Install | Claude is started by |
|---|---|---|
| A row with `C:\Program Files\WindowsApps\Claude_...` | Microsoft Store | `%LOCALAPPDATA%\Microsoft\WindowsApps\claude-desktop.exe` |
| Nothing | Direct download | `%LOCALAPPDATA%\AnthropicClaude\claude.exe` |

The scripts pick the right one themselves. This step is so you know which you have.

✅ **Check:** you know which install you have.

## Step 2: Get the scripts

About 2 minutes.

**2a.** Download this repo (**Code → Download ZIP**, then extract it), or `git clone` it.

**2b.** For Claude Code to use it as a skill, copy the
[`claude-desktop-accounts`](claude-desktop-accounts/) folder to
`%USERPROFILE%\.claude\skills\claude-desktop-accounts`.

✅ **Check:** `%USERPROFILE%\.claude\skills\claude-desktop-accounts\SKILL.md` exists (only if you want the skill).

## Step 3: Make the shortcuts

About 3 minutes.

> ⚠️ **Run this in a normal PowerShell window** (Start → *Windows PowerShell*), not in a
> shell that the Claude app itself opened. The Store version of Claude redirects AppData
> writes from programs it starts into a private copy, so the Start menu shortcut can end
> up invisible to Windows.

**3a. The second window.** Pick its name and a data folder outside AppData:

```powershell
cd <the repo folder>\claude-desktop-accounts\scripts
.\New-ClaudeWindow.ps1 -Name "Claude P" -DataDir "$env:USERPROFILE\Claude-Personal"
```

Runs [`claude-desktop-accounts/scripts/New-ClaudeWindow.ps1`](claude-desktop-accounts/scripts/New-ClaudeWindow.ps1),
which compiles [`claude-desktop-accounts/scripts/launcher.cs`](claude-desktop-accounts/scripts/launcher.cs).

It:

| Makes | Where |
|---|---|
| Icon with the tile and starburst colors swapped (white tile, orange starburst) | `%USERPROFILE%\ClaudeProfiles\claude-p\` (also `icon-preview.png`) |
| `profile.ini` and the launcher `claude-p.exe` | same folder |
| The data folder | `-DataDir` |
| **Claude P** shortcuts, tagged with the launcher's taskbar ID | Desktop and Start menu |

Success looks like:

```
tagged C:\Users\you\Desktop\Claude P.lnk
tagged C:\Users\you\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Claude P.lnk
Done: Claude P
```

**3b. A named shortcut for the main window** (optional, keeps the original icon):

```powershell
.\New-ClaudeWindow.ps1 -Name "Claude W" -Main
```

Options:

| Option | Does |
|---|---|
| `-Icon Original` / `-Icon Swapped` | Override the default (swapped for a second window, original for `-Main`) |
| `-NoDesktop`, `-NoStartMenu` | Skip either shortcut |

Run it again any time. It replaces the shortcuts and writes the icon under a new file
name, which gets past Windows' icon cache.

> ⚠️ **Don't copy `claude-p.exe` to another computer.** It holds this computer's paths.
> Rerun the script there instead.

✅ **Check:** the Desktop shows **Claude P** with a white tile and **Claude W** with the
normal orange one. If the old picture shows, press **F5** on the Desktop.

## Step 4: Sign in to the second window

About 2 minutes.

**4a.** Open **Claude P**. A fresh Claude window opens at **Sign In**.

**4b.** Type the second account's email in **Enter your email** and click **Continue with email**.

**4c.** Type the code from the email into that window. If the email has only a link,
right-click it, **Copy link address**, and paste it into your browser. Don't click
**Open Claude** anywhere: that sends the sign-in to the main window.

> ⚠️ **Don't use Continue with Google here.** It finishes through a `claude://` link that
> always opens the main window. Closing the main window first doesn't help, and
> "Open Claude" is a button, so there's no link to copy and hand over by hand.

✅ **Check:** the bottom-left corner of the Claude P window shows the second account's name.

## Step 5: Copy your Code sessions across

About 3 minutes. Skip this if the second account has no Code sessions in the main window yet.

**5a. Look first** (changes nothing):

```powershell
.\Copy-ClaudeSessions.ps1 -To "$env:USERPROFILE\Claude-Personal"
```

Runs [`claude-desktop-accounts/scripts/Copy-ClaudeSessions.ps1`](claude-desktop-accounts/scripts/Copy-ClaudeSessions.ps1).
It lists each account folder in both windows, with a count and a few session titles:

```
Main window (C:\Users\you\AppData\Local\Claude-Data\claude_...\claude-code-sessions)
  1111aaaa-....\2222bbbb-....  60 sessions  e.g. Trip planning | Resume edits | ...
  3333cccc-....\4444dddd-....  170 sessions  e.g. Quarterly report | Website fixes | ...
Separate window (C:\Users\you\Claude-Personal\claude-code-sessions)
  1111aaaa-....\2222bbbb-....  0 sessions
```

The separate window's folder is the account you signed in with in step 4. Match it to the
main window's folder with the same id.

**5b. Copy:**

```powershell
.\Copy-ClaudeSessions.ps1 -To "$env:USERPROFILE\Claude-Personal" -Copy
```

It copies only sessions the separate window doesn't have, and never deletes.

**5c.** Quit **Claude P** (also from the system tray) and open it again. It reads the list on start.

> ⚠️ **It's a copy.** Both windows can open those sessions, because the chat history
> itself is shared. Don't run the same session in both windows at once. New sessions stay
> in the window you start them in. A session that was running during the copy won't have
> its last messages in the other window.

✅ **Check:** Claude P's sidebar lists the sessions, without "Remote Control disconnected".

## Step 6: Switch the main window's account (if needed)

About 2 minutes. If the main window is signed in to the account you just moved to Claude
P, sign out of it (bottom-left menu) and sign in with the other account. Google sign-in
works normally in the main window. That account's sessions are already in its own folder
and come back on sign-in.

✅ **Check:** each window shows a different account name in the bottom-left corner.

## Step 7: Pin both to the taskbar

About 1 minute. Windows doesn't let scripts pin, so do this by hand:

**7a.** Press the Windows key, type **Claude P**, right-click it, choose **Pin to taskbar**.

**7b.** Same for **Claude W**.

What you'll see:

| Window | Taskbar |
|---|---|
| Claude W | The normal Claude button (the same as before) |
| Claude P, pinned | Its running window groups under the pinned white icon |
| Claude P, not pinned | Its own button, but drawn with Claude's orange icon (Windows uses the Store app's icon) |

> ⚠️ **A pin keeps its icon from the day you pinned it.** After rerunning step 3,
> unpin and pin again.

✅ **Check:** with both windows open, the taskbar has an orange and a white Claude button.

## Copy local MCP servers to the second window

About 5 minutes. Each window has its own **desktop extensions** and its own **servers added
in `claude_desktop_config.json`**, so the second window starts without them. (Claude Code's
servers in `%USERPROFILE%\.claude.json` are shared and need nothing.)

**a. List them** (changes nothing):

```powershell
python .\claude-desktop-accounts\scripts\sync_mcp.py --to "$env:USERPROFILE\Claude-Personal"
```

Runs [`claude-desktop-accounts/scripts/sync_mcp.py`](claude-desktop-accounts/scripts/sync_mcp.py).
Each line shows a server and whether the second window has it: `missing`, `incomplete`,
`same version` or a different version. Servers that carry keys show the variable names,
never the values.

**b. Quit the second window** completely, system tray included.

**c. Copy the ones that belong in that window:**

```powershell
python .\claude-desktop-accounts\scripts\sync_mcp.py --to "$env:USERPROFILE\Claude-Personal" --copy --only linkedin
```

Use `--all` for everything, `--from` to copy the other way, `--replace` to refresh one the
window already has. Changed files are backed up first.

> ⚠️ **Don't copy an extension's folder by hand.** Its `.venv` points at the first window's
> own Python, so the copy breaks if that one changes. The script leaves the `.venv` out and
> the second window builds its own on first start (a few minutes).

> ⚠️ **Saved secrets don't move.** Settings an extension stored encrypted can only be read by
> the window that saved them. The script copies that extension switched off; re-enter them
> in **Settings > Extensions**, then turn it on.

✅ **Check:** open the second window: the server is listed in **Settings > Extensions** (or
**Settings > Developer** for hand-added servers) and its tools work in a chat.

## Links that open the wrong window

Every `claude://` link (sign-in, "Open desktop app" after connecting a connector) opens the
**main** window. Windows lets the Store app keep that link; a registry handler doesn't win.
You lose nothing:
- **Sign-in:** use **Continue with email**, or on a "Use verification code to continue"
  page click **Copy code** and paste it into the second window. Don't click "Sign in here
  instead".
- **Connectors** (Stripe, Gmail…) that end on a **"Connected"** page: the connection is saved
  on your claude.ai account and the second window picks it up on its own. Close the tab and
  switch windows.
- **Connectors that end on "One last check" → "Connect and open desktop app"** (Square, for
  one): that link is what finishes the sign-in, and it reaches the main window instead. Add
  these on the website: in your browser open `claude.ai/settings/connectors`, add the
  connector and sign in there. It's saved on your account and appears in the second window
  (quit and reopen it if it doesn't).
- Before connecting anything for the second window, make sure your browser's claude.ai is
  signed in to that window's account.

## Keep each window to its own Chrome profile

If you use Claude in Chrome, pair each Claude window with the Chrome profile for the same
account: the work window acts only in your work Chrome profile, the personal window only
in your personal one. Never connect the other account's profile, even if it's the only one
available. Tell Claude this once and it saves it as a rule.

To see which Chrome profiles have the Claude extension:

```powershell
$b = "$env:LOCALAPPDATA\Google\Chrome\User Data"
(Get-Content "$b\Local State" -Raw | ConvertFrom-Json).profile.info_cache.PSObject.Properties |
  ForEach-Object { "{0,-10} {1,-25} {2,-35} ext={3}" -f $_.Name, $_.Value.name, $_.Value.user_name,
    (Test-Path "$b\$($_.Name)\Extensions\fcoeoabgfenejglbffodgkkbkcdhcgfn") }
```

Claude lists connected browsers only as "Browser 1" and so on. To find out which profile
that is, ask Claude to open `myaccount.google.com` in it and read the email at the top.

✅ **Check:** ask Claude to open its tab group. The new window shows the right profile's
avatar at the top right.

## Moving to a new computer

1. Back up the second window's `claude-code-sessions` folder (from `-DataDir`) along
   with the main window's data and `%USERPROFILE%\.claude`.
2. On the new computer: install Claude, sign in to the main window once, quit, and
   restore those folders.
3. Rerun step 3 there (the launcher is compiled per computer), then sign in to Claude P
   (step 4).

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| Sign-in opens the main window | Google sign-in's `claude://` link goes to the main window | Email sign-in (step 4) |
| `Unable to move the cache: Access is denied` in the terminal | The window for that data folder was already open; the new launch handed off and exited | Harmless |
| Claude P's sidebar is empty or shows "Remote Control disconnected" | Each window keeps its own session list | Step 5, then restart Claude P |
| Claude P's taskbar button is orange | Not pinned | Step 7 |
| Old icon on the Desktop | Windows icon cache | F5 on the Desktop, or rerun step 3 |
| Claude P shortcut missing from Start | Script was run from a shell the Claude app opened | Rerun step 3 from a normal PowerShell window |
| `Compiling the launcher failed` | csc.exe missing | Check the .NET Framework row in Prerequisites |
| `Expected one signed-in account folder` | Claude P isn't signed in yet, or has two accounts | Step 4 first, or add `-Account <id>` |

## Limits

- One window per data folder: Electron allows a single process per folder.
- Claude draws its own title bar, so there's no title-bar icon to change.
- The launcher re-applies the icon for about 8 minutes after each launch, then exits.
- Unofficial: this relies on how Claude Desktop stores data today. An app update could
  move the session folder or change sign-in.

## Security

- Nothing here reads or copies sign-in tokens. Each window signs in on its own.
- The scripts write only to your user folder, Desktop and Start menu. No admin rights,
  no registry changes.
- `launcher.cs` is about 200 lines. Read it before compiling.

Built by [Jibril Sulaiman](https://github.com/carljibrilsulaimanii).
