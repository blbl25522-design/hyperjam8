# HyperJam8 installer: 8 local players for Hyper Jam.
# Usage: install.bat / uninstall.bat, or
#   powershell -ExecutionPolicy Bypass -File install.ps1 [-Uninstall] [-GamePath "...\Hyper Jam"]
param([switch]$Uninstall, [string]$GamePath = "")
$ErrorActionPreference = "Stop"
$ModName = "HyperJam8"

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

# mods.txt is shared with other UE4SS mods (HyperJamArabic): add/remove only our own line.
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
$modsTxt = Join-Path $dst "ue4ss\Mods\mods.txt"

if ($Uninstall) {
    foreach ($f in "xinput1_3.dll", "HJ8.log", "HJ8.ini") {
        $p = Join-Path $dst $f
        if (Test-Path $p) { Remove-Item $p -Force }
    }
    $m = Join-Path $dst "ue4ss\Mods\$ModName"
    if (Test-Path $m) { Remove-Item $m -Recurse -Force }
    if (Test-Path $modsTxt) { Set-ModEnabled $modsTxt $ModName $false }
    Remove-UE4SSIfUnused $dst
    Write-Host "HyperJam8 removed. / تم حذف مود 8 لاعبين" -ForegroundColor Green
    exit 0
}

$src = Join-Path $PSScriptRoot "Win64"
# UE4SS core + our mod (mods.txt is merged, not overwritten)
Get-ChildItem $src -Exclude "ue4ss" | Copy-Item -Destination $dst -Recurse -Force
New-Item -ItemType Directory -Force (Join-Path $dst "ue4ss\Mods") | Out-Null
Get-ChildItem (Join-Path $src "ue4ss") -Exclude "Mods" | Copy-Item -Destination (Join-Path $dst "ue4ss") -Recurse -Force
Get-ChildItem (Join-Path $src "ue4ss\Mods") -Directory | Copy-Item -Destination (Join-Path $dst "ue4ss\Mods") -Recurse -Force
Set-ModEnabled $modsTxt $ModName $true
$ini = Join-Path $dst "HJ8.ini"
if (-not (Test-Path $ini)) { Copy-Item (Join-Path $PSScriptRoot "HJ8.ini") $ini }

Write-Host "HyperJam8 installed to $dst" -ForegroundColor Green
Write-Host "تم تثبيت مود 8 لاعبين. شغّل اللعبة من Steam." -ForegroundColor Green
$oldPak = Join-Path $GamePath "HyperJam\Content\Paks\HyperJam-WindowsNoEditor_AR_P.pak"
if ((Test-Path $oldPak) -and -not (Test-Path (Join-Path $dst "ue4ss\Mods\HyperJamArabic"))) {
    Write-Host "Note: an Arabic pak is installed but the HyperJamArabic mod is not - install HyperJamArabic too." -ForegroundColor Yellow
    Write-Host "تنبيه: التعريب أصبح مودًا منفصلًا - ثبّت HyperJamArabic أيضًا حتى تظهر الحروف متصلة." -ForegroundColor Yellow
}
