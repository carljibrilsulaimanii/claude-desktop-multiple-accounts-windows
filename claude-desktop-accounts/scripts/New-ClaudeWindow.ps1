<#
  New-ClaudeWindow.ps1 -- make a Claude Desktop shortcut on Windows: either a separate
  window with its own data folder (so it can sign in to a different account), or a named
  shortcut for the main window.
  Author: Jibril Sulaiman (with Claude Code)

  Separate window (own account, own Code session list, own icon and taskbar group):
    .\New-ClaudeWindow.ps1 -Name "Claude P" -DataDir "$env:USERPROFILE\Claude-Personal"
  Named shortcut for the main window, original icon:
    .\New-ClaudeWindow.ps1 -Name "Claude W" -Main

  Creates %USERPROFILE%\ClaudeProfiles\<slug>\ with the icon, profile.ini and, for a
  separate window, a small launcher exe compiled here with the .NET Framework's csc.exe
  (built into Windows). Shortcuts go on the Desktop and in the Start menu.
  Run it from a normal PowerShell window, not from a shell that Claude Desktop started:
  Store-installed Claude redirects AppData writes made by its own child processes.
#>
param(
  [Parameter(Mandatory)] [string]$Name,
  [string]$DataDir,
  [switch]$Main,
  [ValidateSet('Swapped', 'Original')] [string]$Icon,
  [switch]$NoDesktop,
  [switch]$NoStartMenu
)
$ErrorActionPreference = 'Stop'
if (-not $Main -and -not $DataDir) { throw 'Give -DataDir for a separate window, or -Main for the main window.' }
if (-not $Icon) { $Icon = if ($Main) { 'Original' } else { 'Swapped' } }

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$slug = ($Name.ToLower() -replace '[^a-z0-9]+', '-').Trim('-')
$home_ = Join-Path $env:USERPROFILE "ClaudeProfiles\$slug"
New-Item -ItemType Directory -Force $home_ | Out-Null

# ---- find Claude Desktop ---------------------------------------------------------------
$pkg = Get-AppxPackage -Name Claude -ErrorAction SilentlyContinue | Select-Object -First 1
if ($pkg) {
  # Microsoft Store / MSIX install: launch through the app execution alias, which
  # passes arguments through. The exe inside WindowsApps can't be started directly.
  $claudeExe = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\claude-desktop.exe'
  $logo = Join-Path $pkg.InstallLocation 'assets\Square44x44Logo.targetsize-256.png'
} else {
  $claudeExe = Join-Path $env:LOCALAPPDATA 'AnthropicClaude\claude.exe'
  $logo = $null
}
if (-not (Test-Path $claudeExe)) { throw "Claude Desktop not found at $claudeExe. Install it from claude.ai/download." }

# ---- icon ------------------------------------------------------------------------------
Add-Type -AssemblyName System.Drawing
if ($logo -and (Test-Path $logo)) { $src = New-Object System.Drawing.Bitmap $logo }
else { $src = [System.Drawing.Icon]::ExtractAssociatedIcon($claudeExe).ToBitmap() }

function Get-Swapped([System.Drawing.Bitmap]$b) {
  # Swap the tile color and the starburst color: pixel c becomes tile + burst - c, so the
  # tile turns burst-colored, the burst turns tile-colored, and soft edges blend.
  $t = $b.GetPixel([int]($b.Width * 0.12), [int]($b.Height / 2))
  $s = $b.GetPixel([int]($b.Width / 2), [int]($b.Height / 2))
  $n = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  for ($x = 0; $x -lt $b.Width; $x++) {
    for ($y = 0; $y -lt $b.Height; $y++) {
      $c = $b.GetPixel($x, $y)
      $r = [Math]::Min(255, [Math]::Max(0, $t.R + $s.R - $c.R))
      $g = [Math]::Min(255, [Math]::Max(0, $t.G + $s.G - $c.G))
      $l = [Math]::Min(255, [Math]::Max(0, $t.B + $s.B - $c.B))
      $n.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($c.A, $r, $g, $l))
    }
  }
  $n
}

function Save-Ico([System.Drawing.Bitmap]$b, [string]$path) {
  # Multi-size .ico with PNG frames (Windows Vista and later read these).
  $sizes = 256, 48, 32, 16
  $pngs = foreach ($z in $sizes) {
    $r = New-Object System.Drawing.Bitmap $z, $z
    $g = [System.Drawing.Graphics]::FromImage($r)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.DrawImage($b, 0, 0, $z, $z); $g.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $r.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    , $ms.ToArray()
  }
  $w = New-Object System.IO.BinaryWriter ([System.IO.File]::Create($path))
  $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
  $off = 6 + 16 * $sizes.Count
  for ($i = 0; $i -lt $sizes.Count; $i++) {
    $d = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
    $w.Write([byte]$d); $w.Write([byte]$d); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$off); $off += $pngs[$i].Length
  }
  foreach ($p in $pngs) { $w.Write($p) }
  $w.Close()
}

# A new file name each run: Windows caches icons by path, so rewriting the same file
# can keep showing the old picture.
Get-ChildItem $home_ -Filter '*.ico' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
$icoPath = Join-Path $home_ ("$slug-" + (Get-Date -Format 'yyyyMMddHHmmss') + '.ico')
$bmp = if ($Icon -eq 'Swapped') { Get-Swapped $src } else { $src }
Save-Ico $bmp $icoPath
$bmp.Save((Join-Path $home_ 'icon-preview.png'), [System.Drawing.Imaging.ImageFormat]::Png)

# ---- profile.ini: read by the launcher, and by backups to rebuild this window ----------
if (-not $Main) {
  New-Item -ItemType Directory -Force $DataDir | Out-Null
  $DataDir = (Resolve-Path $DataDir).Path
}
@(
  "name=$Name"
  "main=$([bool]$Main)"
  "iconStyle=$Icon"
  "dataDir=$DataDir"
  "appId=Claude.Profile.$slug"
  "icon=$icoPath"
  "claudeExe=$claudeExe"
) | Set-Content (Join-Path $home_ 'profile.ini') -Encoding UTF8

# ---- launcher (separate window only) ---------------------------------------------------
if (-not $Main) {

  $exe = Join-Path $home_ "$slug.exe"
  Get-Process -Name $slug -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Sleep -Milliseconds 500
  $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
  & $csc /nologo /target:winexe /r:System.Management.dll "/win32icon:$icoPath" "/out:$exe" (Join-Path $here 'launcher.cs')
  if ($LASTEXITCODE -ne 0) { throw 'Compiling the launcher failed.' }
}

# ---- shortcuts -------------------------------------------------------------------------
$dirs = @()
if (-not $NoDesktop) { $dirs += [Environment]::GetFolderPath('Desktop') }
if (-not $NoStartMenu) { $dirs += Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs' }
$ws = New-Object -ComObject WScript.Shell
$links = foreach ($d in $dirs) {
  $lnk = Join-Path $d "$Name.lnk"
  $s = $ws.CreateShortcut($lnk)
  if ($Main) { $s.TargetPath = $claudeExe; $s.Arguments = '' }
  else { $s.TargetPath = $exe; $s.Arguments = ''; $s.WorkingDirectory = $home_ }
  $s.IconLocation = "$icoPath,0"
  $s.Description = "Claude Desktop - $Name"
  $s.Save()
  $lnk
}
if (-not $Main -and $links) { & $exe --tag-shortcut @links | Out-Host }

ie4uinit.exe -show
"Done: $Name"
$links | ForEach-Object { "  shortcut  $_" }
"  files     $home_"
if (-not $Main) { "  data      $DataDir" }
