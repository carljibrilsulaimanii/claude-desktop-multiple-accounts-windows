<#
  Copy-ClaudeSessions.ps1 -- copy one account's Code tab session list from the main
  Claude Desktop window into a separate window's data folder.
  Author: Jibril Sulaiman (with Claude Code)

  Each window keeps its own list in <data folder>\claude-code-sessions\<account>\<org>\.
  The chat transcripts themselves live in %USERPROFILE%\.claude\projects, which every
  window reads, so copying the list is enough to see and continue those sessions.

  List the accounts the main window holds (no changes):
    .\Copy-ClaudeSessions.ps1 -To "$env:USERPROFILE\Claude-Personal"
  Copy (sign in to the separate window first so its account folder exists):
    .\Copy-ClaudeSessions.ps1 -To "$env:USERPROFILE\Claude-Personal" -Copy
  Copies only sessions the target doesn't have; never deletes or overwrites.
  Restart the separate window afterwards: it reads the list when it starts.
#>
param(
  [Parameter(Mandatory)] [string]$To,
  [string]$From,
  [string]$Account,
  [switch]$Copy
)
$ErrorActionPreference = 'Stop'
if (-not $From) {
  $From = @(
    Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Claude-Data\claude_*') -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName
    Join-Path $env:APPDATA 'Claude'
  ) | Where-Object { Test-Path (Join-Path $_ 'claude-code-sessions') } | Select-Object -First 1
  if (-not $From) { throw 'Main window data folder not found. Pass -From.' }
}
$src = Join-Path $From 'claude-code-sessions'
$dst = Join-Path $To 'claude-code-sessions'

function Show-Lists($root, $label) {
  "$label ($root)"
  Get-ChildItem $root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
    $acct = $_.Name
    Get-ChildItem $_.FullName -Directory | ForEach-Object {
      $files = Get-ChildItem $_.FullName -Filter 'local_*.json'
      $titles = $files | Sort-Object LastWriteTime -Descending | Select-Object -First 4 | ForEach-Object {
        try { (Get-Content $_.FullName -Raw | ConvertFrom-Json).title } catch { '?' } }
      "  $acct\$($_.Name)  $($files.Count) sessions  e.g. $($titles -join ' | ')"
    }
  }
}
Show-Lists $src 'Main window'
Show-Lists $dst 'Separate window'

# The separate window's signed-in account is the folder it created on sign-in.
$targets = @(Get-ChildItem $dst -Directory -ErrorAction SilentlyContinue | ForEach-Object {
  $a = $_.Name; Get-ChildItem $_.FullName -Directory | ForEach-Object { "$a\$($_.Name)" } })
if ($Account) { $targets = @($targets | Where-Object { $_ -like "$Account*" }) }
if (-not $Copy) { "`nNothing copied. Add -Copy to copy the separate window's account ($($targets -join ', '))."; return }
if ($targets.Count -ne 1) { throw "Expected one signed-in account folder in $dst, found: $($targets -join ', '). Sign in first, or pass -Account." }

$from = Join-Path $src $targets[0]
if (-not (Test-Path $from)) { throw "The main window has no sessions for account $($targets[0])." }
$to = Join-Path $dst $targets[0]
$n = 0
Get-ChildItem $from -Filter 'local_*.json' | ForEach-Object {
  if (-not (Test-Path (Join-Path $to $_.Name))) { Copy-Item $_.FullName $to; $n++ }
}
"`nCopied $n sessions into $to. Restart that window to see them."
