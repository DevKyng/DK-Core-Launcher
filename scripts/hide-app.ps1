# Hide one app from the DK Core Launcher toggle.
# Called by right-clicking an app in the toggle. Adds the app's display name
# to hidden-apps.txt, then rebuilds the toggle so the app disappears.
param([string]$AppName)
$skinRoot = Split-Path $PSScriptRoot -Parent
$hiddenFile = Join-Path $skinRoot "@Resources\hidden-apps.txt"
if ([string]::IsNullOrWhiteSpace($AppName)) { exit }
$existing = @()
if (Test-Path $hiddenFile) { $existing = Get-Content $hiddenFile }
if ($existing -notcontains $AppName) {
    Add-Content -Path $hiddenFile -Value $AppName
}
& (Join-Path $PSScriptRoot "refresh-toggle.ps1")
