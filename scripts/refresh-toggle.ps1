# DK Core Launcher toggle auto-refresh.
# Re-scans the Start Menu for every app, rebuilds the DK Core Launcher Panel.ini,
# and refreshes the Panel skin in Rainmeter. Run at logon + hourly so any
# new app (desktop or web) falls into the toggle automatically.
$ErrorActionPreference = "Stop"

# Paths are derived from this script's location: it lives in
# <Rainmeter Skins>\DK-Core-Launcher\scripts, so the skin root is one level up.
$skinRoot = Split-Path $PSScriptRoot -Parent
$startMenu = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
$allUsers = Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs"
$panelPath = Join-Path $skinRoot "Panel\Panel.ini"

# ---- Exclude: Windows system/admin tools, duplicates, non-app shortcuts ----
$exclude = @(
    "Administrative Tools", "Character Map",
    "Command Prompt", "Component Services", "Computer Management",
    "Control Panel", "dfrgui", "Digital Certificate for VBA Projects",
    "Disk Cleanup", "Event Viewer", "Git Release Notes",
    "Install Additional Tools for Node.js", "iSCSI Initiator",
    "Microsoft Clip Organizer", "Microsoft InfoPath Designer 2010",
    "Microsoft InfoPath Filler 2010", "Microsoft Office 2010 Language Preferences",
    "Microsoft Office 2010 Upload Center", "Microsoft Office Picture Manager",
    "Microsoft SharePoint Workspace 2010", "Magnify", "Memory Diagnostics Tool",
    "Narrator", "ODBC Data Sources (32-bit)", "ODBC Data Sources (64-bit)",
    "On-Screen Keyboard", "PC App Store", "Performance Monitor",
    "Print Management", "Python 3.15 Module Docs (64-bit)", "Quick Assist",
    "RecoveryDrive", "Registry Editor", "Release Notes",
    "Remote Desktop Connection", "Resource Monitor", "Run",
    "Security Configuration Management", "services", "Speech Recognition",
    "Steps Recorder", "System Configuration",
    "System Information", "Task Scheduler", "Telegram Desktop",
    "VLC media player - reset preferences and cache files",
    "VLC media player skinned",
    "Windows Defender Firewall with Advanced Security",
    "Windows Fax and Scan", "Windows Media Player",
    "Windows PowerShell (x86)", "Windows PowerShell ISE",
    "Windows PowerShell ISE (x86)", "Wordpad", "WSL Settings",
    "DeepSeek - Into the Unknown",
    # Runtimes, sync tools and utilities that are not launchable apps.
    # Edit this list to taste: anything named here never appears in the panel.
    "Node.js", "Node.js command prompt", "OneDrive", "Rainmeter",
    "Git GUI", "Task Manager", "WSL"
)

# ---- Display-name shorteners ----
$rename = @{
    "Channel customization - YouTube Studio" = "YT Studio"
    "Microsoft Access 2010" = "Access 2010"
    "Microsoft Excel 2010" = "Excel 2010"
    "Microsoft OneNote 2010" = "OneNote 2010"
    "Microsoft Outlook 2010" = "Outlook 2010"
    "Microsoft PowerPoint 2010" = "PowerPoint 2010"
    "Microsoft Publisher 2010" = "Publisher 2010"
    "Microsoft Word 2010" = "Word 2010"
    "Microsoft Edge" = "Edge"
    "Google Chrome" = "Chrome"
    "Google AI Studio" = "AI Studio"
    "Google Gemini" = "Gemini"
    "Visual Studio Code" = "VS Code"
    "VLC media player" = "VLC"
    "Windows PowerShell" = "PowerShell"
    "Node.js command prompt" = "Node CMD"
    "File Explorer" = "Explorer"
}

# ---- Scan Start Menu .lnk files ----
$results = @()
foreach ($root in @($startMenu, $allUsers)) {
    if (-not (Test-Path $root)) { continue }
    Get-ChildItem $root -Filter *.lnk -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
        $results += [PSCustomObject]@{ Name = $_.BaseName; Path = $_.FullName }
    }
}
# Pattern filter: drop uninstallers, manuals, docs, website links, help, etc.
$skipWords = @('uninstall', 'help', 'readme', 'documentation', 'manual', 'license', 'website', 'support', 'feedback', 'update', 'about')
$seen = @{}
$apps = @()
foreach ($r in $results) {
    if ($seen.ContainsKey($r.Name)) { continue }
    $seen[$r.Name] = $true
    if ($exclude -contains $r.Name) { continue }
    if ($r.Name -match '\(\d+\)$') { continue }
    $lower = $r.Name.ToLower()
    $bad = $false
    foreach ($w in $skipWords) { if ($lower -match [regex]::Escape($w)) { $bad = $true } }
    if ($bad) { continue }
    $display = $r.Name
    if ($rename.ContainsKey($r.Name)) { $display = $rename[$r.Name] }
    $apps += [PSCustomObject]@{ Display = $display; Path = $r.Path }
}
# Windows Terminal (wt.exe) is not always in the Start Menu inventory.
if (Get-Command wt.exe -ErrorAction SilentlyContinue) {
    $apps += [PSCustomObject]@{ Display = "Terminal"; Path = "wt.exe" }
}
# Dedup by display name, sort alphabetically
$seen2 = @{}
$uniq = @()
foreach ($a in ($apps | Sort-Object Display)) {
    if (-not $seen2.ContainsKey($a.Display)) { $seen2[$a.Display] = $true; $uniq += $a }
}
# Hide list: apps the user removed by right-clicking them in the toggle.
# One display name per line. These stay hidden across refreshes until restored.
$hiddenFile = Join-Path $skinRoot "@Resources\hidden-apps.txt"
$hidden = @()
if (Test-Path $hiddenFile) { $hidden = Get-Content $hiddenFile | Where-Object { $_.Trim() -ne "" } }
if ($hidden.Count -gt 0) {
    $uniq = $uniq | Where-Object { $hidden -notcontains $_.Display }
}

# ---- Extract icons (one small PNG per app, into the skin's @Resources\Icons) ----
Add-Type -AssemblyName System.Drawing
$iconDir = Join-Path $skinRoot "@Resources\Icons"
New-Item -ItemType Directory -Force -Path $iconDir | Out-Null
foreach ($a in $uniq) {
    $safe = ($a.Display -replace '[\\/:*?"<>|]', '_')
    $pngPath = Join-Path $iconDir ("$safe.png")
    if (Test-Path $pngPath) { continue }
    try {
        $src = $a.Path
        if ($src -eq "wt.exe") { $src = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\wt.exe" }
        if (-not (Test-Path $src)) { continue }
        $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($src)
        if ($null -eq $icon) { continue }
        $bmp = $icon.ToBitmap()
        $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose(); $icon.Dispose()
    } catch { }
}

# ---- Layout: 4 columns, plus a 2-row footer (Refresh / Show hidden) ----
$COLS = 4
$COL_X = @(8, 153, 298, 443)
$ROW_H = 24
$HEADER_H = 88
$PANEL_W = 592
$FOOTER_H = 48
$rows = [Math]::Ceiling($uniq.Count / $COLS)
$PANEL_H = $HEADER_H + ($rows * $ROW_H) + $FOOTER_H + 10

$L = @()
$L += "[Rainmeter]"
$L += "Update=1000"
$L += "AccurateText=1"
$L += "DynamicWindowSize=1"
$L += ""
$L += "[Metadata]"
$L += "Name=DK Core Launcher Panel"
$L += "Author=Dev Kyng"
$L += "Information=Every app. Click one to launch it; this panel closes immediately and the DK tab stays in the background for at least 3 minutes."
$L += ""
$L += "[MeterBackground]"
$L += "Meter=Shape"
$L += "Shape=Rectangle 0,0,$PANEL_W,$PANEL_H,6 | Fill Color 5,10,20,245 | StrokeWidth 1 | Stroke Color 0,229,255,255"
$L += "X=0"
$L += "Y=0"
$L += ""
$L += "[MeterTopBar]"
$L += "Meter=Shape"
$L += "Shape=Rectangle 0,0,$PANEL_W,3 | Fill Color 0,229,255,255"
$L += "X=0"
$L += "Y=0"
$L += ""
$L += "[MeterTitle]"
$L += "Meter=String"
$L += "Text=> DK Core"
$L += "FontFace=Consolas"
$L += "FontSize=16"
$L += "FontColor=0,229,255,255"
$L += "StringStyle=Bold"
$L += "AntiAlias=1"
$L += "X=14"
$L += "Y=12"
$L += ""
$L += "[MeterPrompt]"
$L += "Meter=String"
$L += "Text=root@dklauncher:~#"
$L += "FontFace=Consolas"
$L += "FontSize=10"
$L += "FontColor=0,255,0,255"
$L += "AntiAlias=1"
$L += "X=14"
$L += "Y=40"
$L += ""
$L += "[MeasureTime]"
$L += "Measure=Time"
$L += "Format=%H:%M:%S"
$L += ""
$L += "[MeasureHour]"
$L += "Measure=Time"
$L += "Format=%H"
$L += ""
$L += "[MeasureMinute]"
$L += "Measure=Time"
$L += "Format=%M"
$L += ""
$L += "[MeasureSecond]"
$L += "Measure=Time"
$L += "Format=%S"
$L += ""
$L += "[MeasureNowSeconds]"
$L += "Measure=Calc"
$L += "Formula=(MeasureHour * 3600 + MeasureMinute * 60 + MeasureSecond)"
$L += ""
$L += "[MeterClock]"
$L += "Meter=String"
$L += "MeasureName=MeasureTime"
$L += "FontFace=Consolas"
$L += "FontSize=10"
$L += "FontColor=0,229,255,255"
$L += "AntiAlias=1"
$L += "X=14"
$L += "Y=58"
$L += ""
$L += "[MeterCount]"
$L += "Meter=String"
$L += "Text=[ APPS ] $($uniq.Count) INSTALLED"
$L += "FontFace=Consolas"
$L += "FontSize=10"
$L += "FontColor=160,170,180,255"
$L += "AntiAlias=1"
$L += "X=$($PANEL_W - 14)"
$L += "Y=58"
$L += "StringAlign=Right"
$L += ""
# Scanlines (faint)
$i = 0
for ($sy = $HEADER_H + 4; $sy -lt ($PANEL_H - 6); $sy += 8) {
    $L += "[MeterScan$i]"
    $L += "Meter=Shape"
    $L += "Shape=Rectangle 0,0,$PANEL_W,1 | Fill Color 0,229,255,18"
    $L += "X=0"
    $L += "Y=$sy"
    $L += ""
    $i++
}
# App rows, column-major (fill down each column).
# Each row: a small 18x18 icon + the name.
# Left-click opens the app, closes this panel immediately, and sends the
# DK tab behind other windows. The Tab skin brings itself back after 3 minutes.
# Right-click hides the app from the toggle.
for ($idx = 0; $idx -lt $uniq.Count; $idx++) {
    $col = [Math]::Floor($idx / $rows)
    $row = $idx % $rows
    $x = $COL_X[$col]
    $y = $HEADER_H + ($row * $ROW_H)
    $display = $uniq[$idx].Display
    $path = $uniq[$idx].Path
    $safe = ($display -replace '[\\/:*?"<>|]', '_')
    $hideScript = Join-Path $skinRoot "scripts\hide-app.ps1"
    $hideAction = "[`"powershell.exe`" `"-NoProfile`" `"-ExecutionPolicy`" `"Bypass`" `"-File`" `"$hideScript`" `"$display`"]"
    $launchAction = "[`"$path`"][!SetVariable FadeStarted `"[MeasureNowSeconds]`" `"DK-Core-Launcher\Tab`"][!ZPos -2 `"DK-Core-Launcher\Tab`"][!DeactivateConfig `"DK-Core-Launcher\Panel`"]"
    $L += "[AppIcon$idx]"
    $L += "Meter=Image"
    $L += "ImageName=#@#Icons\$safe.png"
    $L += "W=18"
    $L += "H=18"
    $L += "X=$x"
    $L += "Y=$($y + 3)"
    $L += "ToolTipText=$display - left-click to open and close panel, right-click to remove from toggle"
    $L += "LeftMouseUpAction=$launchAction"
    $L += "RightMouseUpAction=$hideAction"
    $L += ""
    $L += "[App$idx]"
    $L += "Meter=String"
    $L += "Text=$display"
    $L += "FontFace=Consolas"
    $L += "FontSize=10"
    $L += "FontColor=200,220,230,255"
    $L += "AntiAlias=1"
    $L += "X=$($x + 22)"
    $L += "Y=$y"
    $L += "ToolTipText=$display - left-click to open and close panel, right-click to remove from toggle"
    $L += "LeftMouseUpAction=$launchAction"
    $L += "RightMouseUpAction=$hideAction"
    $L += 'MouseOverAction=[!SetOption #CURRENTSECTION# FontColor "0,229,255,255"][!UpdateMeter #CURRENTSECTION#][!Redraw]'
    $L += 'MouseLeaveAction=[!SetOption #CURRENTSECTION# FontColor "200,220,230,255"][!UpdateMeter #CURRENTSECTION#][!Redraw]'
    $L += ""
}
# Footer: refresh (pick up new apps now) + show hidden apps (bring back removed ones)
$footerY = $HEADER_H + ($rows * $ROW_H) + 4
$L += "[MeterFooterSep]"
$L += "Meter=Shape"
$L += "Shape=Rectangle 0,0,$($PANEL_W - 16),1 | Fill Color 0,229,255,80"
$L += "X=8"
$L += "Y=$footerY"
$L += ""
$L += "[MeterRefresh]"
$L += "Meter=String"
$L += "Text=Refresh apps - pick up new apps now"
$L += "FontFace=Consolas"
$L += "FontSize=10"
$L += "FontColor=0,229,255,255"
$L += "AntiAlias=1"
$L += "X=14"
$L += "Y=$($footerY + 8)"
$refreshScript = Join-Path $skinRoot "scripts\refresh-toggle.ps1"
$L += "LeftMouseUpAction=[`"powershell.exe`" `"-NoProfile`" `"-ExecutionPolicy`" `"Bypass`" `"-File`" `"$refreshScript`"]"
$L += "ToolTipText=Re-scan for new apps and rebuild the toggle now"
$L += ""
$L += "[MeterShowHidden]"
$L += "Meter=String"
$L += "Text=Show hidden apps - bring back removed ones"
$L += "FontFace=Consolas"
$L += "FontSize=10"
$L += "FontColor=160,170,180,255"
$L += "AntiAlias=1"
$L += "X=14"
$L += "Y=$($footerY + 30)"
$showHiddenScript = Join-Path $skinRoot "scripts\show-hidden.ps1"
$L += "LeftMouseUpAction=[`"powershell.exe`" `"-NoProfile`" `"-ExecutionPolicy`" `"Bypass`" `"-File`" `"$showHiddenScript`"]"
$L += "ToolTipText=Bring back every app you removed from the toggle"
$L += ""

$content = ($L -join "`r`n")
# Write UTF-8 with BOM so non-ASCII app names read correctly
[System.IO.File]::WriteAllText($panelPath, $content, (New-Object System.Text.UTF8Encoding($true)))
Write-Output "REFRESHED_APPS=$($uniq.Count) ROWS=$rows PANEL_H=$PANEL_H"

# Refresh just the Panel skin in the running Rainmeter (no restart needed)
$rainmeter = @(
    (Join-Path $env:ProgramFiles "Rainmeter\Rainmeter.exe"),
    (Join-Path ${env:ProgramFiles(x86)} "Rainmeter\Rainmeter.exe")
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if ($rainmeter) {
    & $rainmeter "!Refresh" "DK-Core-Launcher\Panel"
    Write-Output "PANEL_REFRESHED"
} else {
    Write-Output "RAINMETER_NOT_FOUND - panel written, refresh the skin manually"
}
