# Bring back every app that was hidden from the DK Core Launcher toggle.
# Called by the "Show hidden apps" row in the toggle. Clears hidden-apps.txt,
# then rebuilds the toggle so the hidden apps reappear.
$skinRoot = Split-Path $PSScriptRoot -Parent
$hiddenFile = Join-Path $skinRoot "@Resources\hidden-apps.txt"
if (Test-Path $hiddenFile) { Remove-Item $hiddenFile -Force }
& (Join-Path $PSScriptRoot "refresh-toggle.ps1")
