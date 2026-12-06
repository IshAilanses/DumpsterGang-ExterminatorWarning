# DGExterminatorWarning installer (mod only)
# Use this version if UE4SS is ALREADY installed in Dumpster Gang.
# Run with:  powershell -ExecutionPolicy Bypass -File install.ps1

param(
    [string]$GameWin64 = "",
    [switch]$Force
)

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "=== DGExterminatorWarning installer (mod only) ===" -ForegroundColor Cyan
Write-Host ""

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$payload = Join-Path $here "payload"
if (-not (Test-Path $payload)) {
    Write-Host "ERROR: payload folder not found next to this script." -ForegroundColor Red
    exit 1
}

function Find-GameWin64 {
    $candidates = New-Object System.Collections.Generic.List[string]

    $vdfPaths = @(
        "C:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf",
        "D:\Steam\steamapps\libraryfolders.vdf",
        "D:\App\Steam\steamapps\libraryfolders.vdf",
        "E:\Steam\steamapps\libraryfolders.vdf"
    )
    $steamPath = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if ($steamPath) { $vdfPaths += (Join-Path $steamPath "steamapps\libraryfolders.vdf") }

    foreach ($v in $vdfPaths) {
        if (Test-Path $v) {
            $raw = Get-Content $v -Raw
            foreach ($m in [regex]::Matches($raw, '"path"\s+"([^"]+)"')) {
                $lib = $m.Groups[1].Value -replace '\\\\', '\'
                $candidates.Add((Join-Path $lib "steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64"))
            }
        }
    }

    if ($steamPath) {
        $candidates.Add((Join-Path $steamPath "steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64"))
    }

    foreach ($d in @("C:", "D:", "E:", "F:", "G:")) {
        $candidates.Add("$d\Steam\steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64")
        $candidates.Add("$d\SteamLibrary\steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64")
        $candidates.Add("$d\App\Steam\steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64")
        $candidates.Add("$d\Program Files (x86)\Steam\steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64")
    }

    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c "RaccoonGame-Win64-Shipping.exe")) { return $c }
    }
    return $null
}

if ([string]::IsNullOrWhiteSpace($GameWin64)) {
    Write-Host "Looking for Dumpster Gang..." -ForegroundColor Yellow
    $GameWin64 = Find-GameWin64
}

if (-not $GameWin64 -or -not (Test-Path (Join-Path $GameWin64 "RaccoonGame-Win64-Shipping.exe"))) {
    Write-Host ""
    Write-Host "Could not find the game automatically." -ForegroundColor Red
    Write-Host 'Pass it manually: -GameWin64 "D:\...\Dumpster Gang\RaccoonGame\Binaries\Win64"'
    Write-Host ""
    exit 1
}

Write-Host "Game folder: $GameWin64" -ForegroundColor Green

if (-not (Test-Path (Join-Path $GameWin64 "ue4ss\UE4SS.dll"))) {
    Write-Host ""
    Write-Host "UE4SS is not installed in this folder." -ForegroundColor Red
    Write-Host "Use the full package instead, or install UE4SS first." -ForegroundColor Yellow
    exit 1
}

$proc = Get-Process "RaccoonGame-Win64-Shipping" -ErrorAction SilentlyContinue
if ($proc) {
    if (-not $Force) {
        Write-Host "Dumpster Gang is running. Close it first, or rerun with -Force." -ForegroundColor Red
        exit 1
    }
    $proc | Stop-Process -Force
    Start-Sleep -Seconds 3
}

$copied = 0
Get-ChildItem $payload -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($payload.Length).TrimStart('\')
    $dest = Join-Path $GameWin64 $rel
    $destDir = Split-Path -Parent $dest
    if (-not (Test-Path $destDir)) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }
    Copy-Item $_.FullName $dest -Force
    $copied++
}
Write-Host "Copied $copied file(s)." -ForegroundColor Green

$modsTxt = Join-Path $GameWin64 "ue4ss\Mods\mods.txt"
$lines = @()
if (Test-Path $modsTxt) { $lines = Get-Content $modsTxt }
$hasLine = $false
foreach ($l in $lines) { if ($l -match '^\s*DGExterminatorWarning\s*:') { $hasLine = $true } }
if (-not $hasLine) {
    if (Test-Path $modsTxt) { Copy-Item $modsTxt "$modsTxt.bak" -Force }
    $lines += "DGExterminatorWarning : 1"
    Set-Content -Path $modsTxt -Value $lines -Encoding ASCII
    Write-Host "Added DGExterminatorWarning to mods.txt" -ForegroundColor Green
} else {
    Write-Host "mods.txt already lists the mod." -ForegroundColor Green
}

Write-Host ""
Write-Host "Done. Start the game and press F9 to test." -ForegroundColor Cyan
Write-Host ""


# ---- keep the window open so a double-click failure is readable ----
if ($Host.Name -eq 'ConsoleHost') {
    Write-Host ""
    Write-Host "Press Enter to close..." -ForegroundColor DarkGray
    Read-Host | Out-Null
}