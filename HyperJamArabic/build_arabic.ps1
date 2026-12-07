# Builds the Arabic patch pak from your own copy of Hyper Jam.
# Usage: powershell -ExecutionPolicy Bypass -File build_arabic.ps1 -GamePak "...\HyperJam-WindowsNoEditor.pak" -Out "...\HyperJam-WindowsNoEditor_AR_P.pak"
param([Parameter(Mandatory = $true)][string]$GamePak, [Parameter(Mandatory = $true)][string]$Out,
      [string]$Font = "NotoSansArabic-Bold")
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
if (-not ("HJArabic" -as [type])) {
    Add-Type -Path (Join-Path $here "builder\ArabicBuilder.cs") -ReferencedAssemblies System.Drawing
}
[HJArabic]::Log = [Action[string]] { param($m) Write-Host "  $m" }
[void][HJArabic]::Build($GamePak, (Join-Path $here "data"), $Out, $Font)
