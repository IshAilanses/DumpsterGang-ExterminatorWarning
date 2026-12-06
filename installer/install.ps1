# DGExterminatorWarning installer
# Installs the UE4SS Lua mod (and optionally the UE4SS runtime) into Dumpster Gang.
# Run with:  powershell -ExecutionPolicy Bypass -File install.ps1

param(
    [string]$GameWin64 = "",
    [switch]$Force
)

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "=== DGExterminatorWarning installer ===" -ForegroundColor Cyan
Write-Host ""

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$payload = Join-Path $here "payload"
if (-not (Test-Path $payload)) {
    Write-Host "ERROR: payload folder not found next to this script." -ForegroundColor Red
    exit 1
}

# ---------- locate the game ----------
function Find-GameWin64 {
    $candidates = New-Object System.Collections.Generic.List[string]

    # Steam library folders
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
    Write-Host "Run again and pass the Win64 folder, for example:" -ForegroundColor Yellow
    Write-Host '  powershell -ExecutionPolicy Bypass -File install.ps1 -GameWin64 "D:\Steam\steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64"'
    Write-Host ""
    exit 1
}

Write-Host "Game folder: $GameWin64" -ForegroundColor Green

# ---------- close the game if running ----------
$proc = Get-Process "RaccoonGame-Win64-Shipping" -ErrorAction SilentlyContinue
if ($proc) {
    if (-not $Force) {
        Write-Host ""
        Write-Host "Dumpster Gang is running. Close it first, or rerun with -Force to kill it." -ForegroundColor Red
        exit 1
    }
    Write-Host "Closing the game..." -ForegroundColor Yellow
    $proc | Stop-Process -Force
    Start-Sleep -Seconds 3
}

# ---------- copy files ----------
$copied = 0
Get-ChildItem $payload -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($payload.Length).TrimStart('\')
    $dest = Join-Path $GameWin64 $rel
    $destDir = Split-Path -Parent $dest
    if (-not (Test-Path $destDir)) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }

    $doCopy = $true
    if ((Test-Path $dest) -and -not $Force) {
        # never overwrite an existing UE4SS runtime or mods.txt without asking
        if ($rel -ieq "ue4ss\Mods\mods.txt" -or $rel -match '^ue4ss\\UE4SS\.dll$' -or $rel -match '^dwmapi\.dll$' -or $rel -match '^ue4ss\\UE4SS-settings\.ini$') {
            $doCopy = $false
        }
    }
    if ($doCopy) {
        Copy-Item $_.FullName $dest -Force
        $copied++
    }
}
Write-Host "Copied $copied file(s)." -ForegroundColor Green

# ---------- make sure the mod is enabled ----------
$modsDir = Join-Path $GameWin64 "ue4ss\Mods"
$modsTxt = Join-Path $modsDir "mods.txt"

if (Test-Path $modsTxt) {
    $lines = Get-Content $modsTxt
    $hasLine = $false
    foreach ($l in $lines) {
        if ($l -match '^\s*DGExterminatorWarning\s*:') { $hasLine = $true }
    }
    if (-not $hasLine) {
        Copy-Item $modsTxt "$modsTxt.bak" -Force
        $lines += "DGExterminatorWarning : 1"
        Set-Content -Path $modsTxt -Value $lines -Encoding ASCII
        Write-Host "Added DGExterminatorWarning to mods.txt (backup: mods.txt.bak)" -ForegroundColor Green
    } else {
        Write-Host "mods.txt already lists the mod." -ForegroundColor Green
    }
} else {
    Set-Content -Path $modsTxt -Value @("DGExterminatorWarning : 1") -Encoding ASCII
    Write-Host "Created mods.txt" -ForegroundColor Green
}

# ---------- verify ----------
$modDir = Join-Path $modsDir "DGExterminatorWarning"
$mainLua = Join-Path $modDir "Scripts\main.lua"
$ue4ssDll = Join-Path $GameWin64 "ue4ss\UE4SS.dll"
$proxyDll = Join-Path $GameWin64 "dwmapi.dll"

Write-Host ""
Write-Host "=== result ===" -ForegroundColor Cyan
if (Test-Path $mainLua) { Write-Host "  mod files      : OK" -ForegroundColor Green } else { Write-Host "  mod files      : MISSING" -ForegroundColor Red }
if (Test-Path $ue4ssDll) { Write-Host "  UE4SS.dll      : OK" -ForegroundColor Green } else { Write-Host "  UE4SS.dll      : MISSING (install UE4SS first)" -ForegroundColor Yellow }
if (Test-Path $proxyDll) { Write-Host "  dwmapi proxy   : OK" -ForegroundColor Green } else { Write-Host "  dwmapi proxy   : MISSING (UE4SS not injected)" -ForegroundColor Yellow }
Write-Host ""
Write-Host "Start the game. You should see these lines in ue4ss\UE4SS.log:" -ForegroundColor Yellow
Write-Host '  [DGExterminatorWarning] hook OK -> MC_PlayAttackMontageOnClients' -ForegroundColor DarkGray
Write-Host '  [DGExterminatorWarning] hook OK -> Server_AttemptToAttackRaccoon' -ForegroundColor DarkGray
Write-Host '  [DGExterminatorWarning] hook OK -> AttemptToAttackRaccoon_Int' -ForegroundColor DarkGray
Write-Host '  [DGExterminatorWarning] hook OK -> ExterminatorDamageTrace_Int' -ForegroundColor DarkGray
Write-Host ""
Write-Host "Press F9 in game to fire a test warning." -ForegroundColor Yellow
Write-Host ""


# ---- keep the window open so a double-click failure is readable ----
if ($Host.Name -eq 'ConsoleHost') {
    Write-Host ""
    Write-Host "Press Enter to close..." -ForegroundColor DarkGray
    Read-Host | Out-Null
}