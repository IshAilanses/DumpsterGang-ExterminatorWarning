# DGExterminatorWarning uninstaller
#
# Remove just the mod:
#   powershell -ExecutionPolicy Bypass -File uninstall.ps1
#
# Remove the mod AND the UE4SS runtime (dwmapi.dll + ue4ss folder):
#   powershell -ExecutionPolicy Bypass -File uninstall.ps1 -RemoveUE4SS
#
# -RemoveUE4SS wipes every UE4SS mod, not only this one.

param(
    [string]$GameWin64 = "",
    [switch]$RemoveUE4SS,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "=== DGExterminatorWarning uninstaller ===" -ForegroundColor Cyan
Write-Host ""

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
    Write-Host 'Pass it manually: -GameWin64 "D:\...\RaccoonGame\Binaries\Win64"'
    Write-Host ""
    exit 1
}

Write-Host "Game folder: $GameWin64" -ForegroundColor Green

$proc = Get-Process "RaccoonGame-Win64-Shipping" -ErrorAction SilentlyContinue
if ($proc) {
    if (-not $Force) {
        Write-Host "Dumpster Gang is running. Close it first, or rerun with -Force." -ForegroundColor Red
        exit 1
    }
    $proc | Stop-Process -Force
    Start-Sleep -Seconds 3
}

# ---------- 1. remove the mod folder ----------
$modDir = Join-Path $GameWin64 "ue4ss\Mods\DGExterminatorWarning"
if (Test-Path $modDir) {
    Remove-Item $modDir -Recurse -Force
    Write-Host "Removed mod folder." -ForegroundColor Green
} else {
    Write-Host "Mod folder not found (already removed?)." -ForegroundColor Yellow
}

# ---------- 2. clean mods.txt ----------
$modsTxt = Join-Path $GameWin64 "ue4ss\Mods\mods.txt"
if (Test-Path $modsTxt) {
    $lines = Get-Content $modsTxt
    $kept = @()
    $removed = 0
    foreach ($l in $lines) {
        if ($l -match '^\s*DGExterminatorWarning\s*:') { $removed++; continue }
        $kept += $l
    }
    if ($removed -gt 0) {
        Copy-Item $modsTxt "$modsTxt.bak" -Force
        Set-Content -Path $modsTxt -Value $kept -Encoding ASCII
        Write-Host "Removed $removed line(s) from mods.txt (backup: mods.txt.bak)" -ForegroundColor Green
    } else {
        Write-Host "mods.txt had no entry for the mod." -ForegroundColor Green
    }
}

# ---------- 3. optionally remove the UE4SS runtime ----------
if ($RemoveUE4SS) {
    Write-Host ""
    Write-Host "Removing UE4SS runtime (this disables ALL UE4SS mods)..." -ForegroundColor Yellow
    $targets = @(
        (Join-Path $GameWin64 "dwmapi.dll"),
        (Join-Path $GameWin64 "ue4ss")
    )
    foreach ($t in $targets) {
        if (Test-Path $t) {
            Remove-Item $t -Recurse -Force
            Write-Host "  removed $t" -ForegroundColor Green
        }
    }
    Write-Host "UE4SS runtime removed." -ForegroundColor Green
} else {
    Write-Host ""
    Write-Host "UE4SS runtime kept (other mods keep working)." -ForegroundColor Green
    Write-Host "To remove it too, rerun with -RemoveUE4SS" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "Done." -ForegroundColor Cyan
Write-Host ""


# ---- keep the window open so a double-click failure is readable ----
if ($Host.Name -eq 'ConsoleHost') {
    Write-Host ""
    Write-Host "Press Enter to close..." -ForegroundColor DarkGray
    Read-Host | Out-Null
}