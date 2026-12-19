#Requires -Version 5.1
<#
.SYNOPSIS
  Claude Code SessionStart hook for the shared NixOS/Windows setup.

.DESCRIPTION
  Registered in settings.json by bootstrap.ps1. Runs however Claude is
  started (claude, headroom wrap claude, VS Code). All the sharing logic is
  in claude-shared.py next to this script, the same code NixOS runs, so
  both OSes behave identically. This wrapper only finds Python and calls it:

    (no switch)        claude-shared.py --os windows hook
    -InstallOnly       claude-shared.py --os windows plugins
    -ConfirmRemovals   claude-shared.py --os windows removals --confirm
    -RestoreRemovals   claude-shared.py --os windows removals --restore

  Python: the machine-wide install (C:\Program Files\Python3*) first, so
  every Windows user gets the same one; then the py launcher; then python on
  PATH. Without Python nothing is shared or removed this session (never read
  as "uninstalled"); that is logged once to hook-windows.log.

  Writes one line to stdout, naming the OS for the session (hook stdout
  becomes session context), and nothing else.
#>
param([switch]$InstallOnly, [switch]$ConfirmRemovals, [switch]$RestoreRemovals)

$ErrorActionPreference = 'Stop'
$SyncDir    = $PSScriptRoot
$SharedRoot = Split-Path -Parent $SyncDir
$Script     = Join-Path $SyncDir 'claude-shared.py'
$LogFile    = Join-Path $SyncDir 'hook-windows.log'
$IsHook     = -not ($InstallOnly -or $ConfirmRemovals -or $RestoreRemovals)

function Find-Python {
  $machine = @(Get-ChildItem -Path "$env:ProgramFiles\Python3*\python.exe" -ErrorAction SilentlyContinue |
    Sort-Object { [int]($_.Directory.Name -replace '\D', '') } -Descending)
  if ($machine) { return @($machine[0].FullName) }
  $py = Get-Command py.exe -ErrorAction SilentlyContinue
  if ($py) { return @($py.Source, '-3') }
  # Skip the Microsoft Store alias: it opens the Store instead of running.
  $path = Get-Command python.exe -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*\WindowsApps\*' } | Select-Object -First 1
  if ($path) { return @($path.Source) }
}

try {
  if (-not (Test-Path -LiteralPath $Script)) { exit 0 }
  # @() keeps a one-path result an array; a bare string would index as its first letter.
  $python = @(Find-Python)
  if ($python.Count -eq 0) {
    if ($IsHook) {
      [Console]::Out.WriteLine("Session OS: Windows, user $env:USERNAME. Dual-boot with NixOS; the shared drive is E:\ here (/mnt/E_Drive on NixOS). Use Windows commands and paths (PowerShell, or Git Bash for the Bash tool); never NixOS/Linux-only commands (nix, nixos-rebuild, systemctl, /etc, /mnt/E_Drive paths). Don't re-check the OS.")
    }
    $flag = Join-Path $SyncDir "state\no-python-$env:USERNAME"
    if (-not (Test-Path -LiteralPath $flag)) {
      Add-Content -LiteralPath $LogFile -Value "$(Get-Date -Format s) no Python for $env:USERNAME; nothing is shared until it is installed (winget install Python.Python.3.13 --scope machine)"
      New-Item -ItemType File -Force -Path $flag | Out-Null
    }
    exit 0
  }
  Remove-Item -LiteralPath (Join-Path $SyncDir "state\no-python-$env:USERNAME") -ErrorAction SilentlyContinue
  $common = @('--os', 'windows', '--shared', $SharedRoot, '--manifest', (Join-Path $SyncDir 'shared.json'),
    '--claude-dir', (Join-Path $env:USERPROFILE '.claude'), '--home', $env:USERPROFILE)
  if ($InstallOnly) { $cmd = @('plugins') }
  elseif ($ConfirmRemovals) { $cmd = @('removals', '--confirm') }
  elseif ($RestoreRemovals) { $cmd = @('removals', '--restore') }
  else { $cmd = @('hook') }
  $exe = $python[0]; $pre = @($python | Select-Object -Skip 1)
  & $exe @pre $Script @common @cmd
  if (-not $IsHook) { exit $LASTEXITCODE }
} catch {
  Add-Content -LiteralPath $LogFile -Value "$(Get-Date -Format s) hook failed: $_"
}
exit 0
