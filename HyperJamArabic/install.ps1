# HyperJamArabic installer: Arabic translation of Hyper Jam (menus, perks, rules, headings).
# The translation pak is built on your PC from your own game files, then a small UE4SS Lua mod
# fixes Arabic letter joining in the game's text widgets.
# Usage: install.bat / uninstall.bat, or
#   powershell -ExecutionPolicy Bypass -File install.ps1 [-Uninstall] [-GamePath "...\Hyper Jam"]
param([switch]$Uninstall, [string]$GamePath = "")
$ErrorActionPreference = "Stop"
$ModName = "HyperJamArabic"
$PakName = "HyperJam-WindowsNoEditor_AR_P.pak"

function Find-Game {
    $roots = @()
    $steam = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if ($steam) {
        $roots += $steam
        $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) { $roots += $m.Groups[1].Value -replace '\\\\', '\' }
        }
    }
    foreach ($r in $roots | Select-Object -Unique) {
        # Steam can list libraries on drives that no longer exist (removed or unplugged disks).
        # Join-Path throws on a missing drive, so build the path as text and skip it on error.
        $p = $r.TrimEnd('\', '/') + "\steamapps\common\Hyper Jam"
        try { if (Test-Path -LiteralPath "$p\HyperJam\Binaries\Win64\HyperJamSteam.exe") { return $p } } catch { }
    }
    return $null
}

# mods.txt is shared with other UE4SS mods (HyperJam8): add/remove only our own line.
function Set-ModEnabled($modsTxt, $name, [bool]$enabled) {
    $lines = @()
    if (Test-Path $modsTxt) { $lines = @(Get-Content $modsTxt) }
    $lines = @($lines | Where-Object { $_ -notmatch ("^\s*" + [regex]::Escape($name) + "\s*:") })
    if ($enabled) { $lines = @("$name : 1") + $lines }
    if (-not ($lines | Where-Object { $_ -match "^\s*Keybinds\s*:" })) {
        $lines += ""; $lines += "; Built-in keybinds, do not move up!"; $lines += "Keybinds : 0"
    }
    Set-Content -Path $modsTxt -Value $lines -Encoding ASCII
}

function Remove-UE4SSIfUnused($dst) {
    $mods = Join-Path $dst "ue4ss\Mods"
    $left = @(Get-ChildItem $mods -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne "shared" -and $_.Name -ne "Keybinds" })
    if ($left.Count -eq 0) {
        Remove-Item (Join-Path $dst "ue4ss") -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item (Join-Path $dst "dwmapi.dll") -Force -ErrorAction SilentlyContinue
    }
}

if (-not $GamePath) { $GamePath = Find-Game }
if (-not $GamePath -or -not (Test-Path (Join-Path $GamePath "HyperJam\Binaries\Win64\HyperJamSteam.exe"))) {
    Write-Host "Hyper Jam not found. Run again with -GamePath ""D:\SteamLibrary\steamapps\common\Hyper Jam""" -ForegroundColor Red
    Write-Host "لم يتم العثور على اللعبة. استخدم -GamePath مع مسار مجلد Hyper Jam" -ForegroundColor Red
    exit 1
}
if (Get-Process HyperJamSteam -ErrorAction SilentlyContinue) {
    Write-Host "Close Hyper Jam first. / أغلق اللعبة أولاً" -ForegroundColor Yellow
    exit 1
}
$dst = Join-Path $GamePath "HyperJam\Binaries\Win64"
$paks = Join-Path $GamePath "HyperJam\Content\Paks"
$modsTxt = Join-Path $dst "ue4ss\Mods\mods.txt"

if ($Uninstall) {
    $p = Join-Path $paks $PakName
    if (Test-Path $p) { Remove-Item $p -Force }
    $m = Join-Path $dst "ue4ss\Mods\$ModName"
    if (Test-Path $m) { Remove-Item $m -Recurse -Force }
    if (Test-Path $modsTxt) { Set-ModEnabled $modsTxt $ModName $false }
    Remove-UE4SSIfUnused $dst
    Write-Host "Arabic translation removed. / تم حذف التعريب" -ForegroundColor Green
    exit 0
}

Write-Host "Building the Arabic pak from your game files... / جاري بناء ملف التعريب من ملفات لعبتك..." -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "build_arabic.ps1") -GamePak (Join-Path $paks "HyperJam-WindowsNoEditor.pak") -Out (Join-Path $paks $PakName)

$src = Join-Path $PSScriptRoot "Win64"
Get-ChildItem $src -Exclude "ue4ss" | Copy-Item -Destination $dst -Recurse -Force
New-Item -ItemType Directory -Force (Join-Path $dst "ue4ss\Mods") | Out-Null
Get-ChildItem (Join-Path $src "ue4ss") -Exclude "Mods" | Copy-Item -Destination (Join-Path $dst "ue4ss") -Recurse -Force
Get-ChildItem (Join-Path $src "ue4ss\Mods") -Directory | Copy-Item -Destination (Join-Path $dst "ue4ss\Mods") -Recurse -Force
Set-ModEnabled $modsTxt $ModName $true

Write-Host "Arabic translation installed. / تم تثبيت التعريب. شغّل اللعبة من Steam." -ForegroundColor Green
