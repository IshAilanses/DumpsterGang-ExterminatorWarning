# Dumpster Gang — Exterminator Attack Warning

A UE4SS Lua mod for **Dumpster Gang** that gives you a readable heads-up before the Exterminator's kick lands: an on-screen warning banner plus a short wind-up so you actually have time to react.

> Works on the game's own warning widget, so the prompt looks native — same font, same outline, same animation as the game's own "Exterminator is coming" alert.

## What it does

| Feature | Behaviour |
| --- | --- |
| **Warning banner** | Shows `AlertText` on the game's built-in `UI_ExterminatorEnterWarning` widget, centred on screen, auto-dismissed after `message_lifetime` seconds. |
| **Wind-up** | Writes `CustomTimeDilation = windup_speed` (0.05) on the Exterminator for `windup_seconds`, then restores the original value. Animation, movement and hit timing all slow down together, so the kick visibly telegraphs. |
| **Cooldown** | At most one banner per `warn_cooldown_seconds`, so a swarm of Exterminators doesn't spam your screen. |
| **Test key** | `F9` fires a warning on demand. |

## Install

### Option A — one-click installer (recommended)

1. Download `DGExterminatorWarning_v1.2.1_full.zip` from [Releases](../../releases).
2. Extract it anywhere.
3. **Double-click `install.bat`** — do **not** right-click `install.ps1` and pick "Run with PowerShell": the default `Restricted` execution policy blocks it and the window closes instantly.
4. Launch the game. Done.

The installer locates your Steam library automatically, copies UE4SS + the mod, and appends the entry to `mods.txt`. Existing files are never overwritten.

### Option B — mod only

Already running UE4SS? Grab `DGExterminatorWarning_v1.2.1_modonly.zip`, extract, and drop the `DGExterminatorWarning` folder into:

```
Dumpster Gang\RaccoonGame\Binaries\Win64\ue4ss\Mods\
```

The folder ships with `enabled.txt`, so no `mods.txt` edit is needed.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File uninstall.ps1
```

Removes the mod folder and its `mods.txt` entry. Add `-RemoveUE4SS` to also delete the UE4SS runtime (this disables every UE4SS mod you have).

## Configuration

Edit `ue4ss\Mods\DGExterminatorWarning\Scripts\config.lua`:

```lua
return {
    enabled              = true,
    windup_seconds       = 1.05,     -- how long the attack is slowed (0 disables the wind-up)
    windup_speed         = 0.05,     -- time dilation applied during the wind-up (0.05 = 5%)     -- how long the attack is slowed (0 disables the wind-up)
    warn_cooldown_seconds= 2.5,      -- minimum gap between two banners
    message_text         = "灭杀员要打你了！",
    message_lifetime     = 2.0,      -- seconds the banner stays on screen
    freeze_animation     = true,     -- false = banner only, no wind-up
    test_key             = "F9",
    debug                = false,    -- true = verbose UE4SS.log output
}
```

## Verify it works

1. Start the game and get into a run.
2. Press `F9` — a centred banner should appear.
3. `UE4SS.log` should contain:

```
[DGExterminatorWarning] hook OK -> MC_PlayAttackMontageOnClients (id 5)
[DGExterminatorWarning] hook OK -> Server_AttemptToAttackRaccoon (id 6)
[DGExterminatorWarning] hook OK -> AttemptToAttackRaccoon_Int (id 7)
[DGExterminatorWarning] hook OK -> ExterminatorDamageTrace_Int (id 8)
```

## How it works

```
BP_Exterminator_C:MC_PlayAttackMontageOnClients   ─┐
BP_Exterminator_C:Server_AttemptToAttackRaccoon   ─┤  RegisterHook
BP_Exterminator_C:AttemptToAttackRaccoon_Int      ─┤  (retries every 2 s while the
BP_Exterminator_C:ExterminatorDamageTrace_Int     ─┘   Exterminator class isn't loaded yet)
                    │
                    ▼
          cooldown gate (per actor)
                    │
        ┌───────────┴───────────┐
        ▼                       ▼
UMG banner               animation wind-up
WidgetBlueprintLibrary   Actor.CustomTimeDilation = windup_speed (0.05)
  :Create(                → wait windup_seconds
    PC,                   → Actor.CustomTimeDilation = base
    UI_ExterminatorEnterWarning_C,
    PC)
  → AlertTextText = FText
  → SetVisibility(0)
  → AddToViewport(150)
  → RemoveFromParent() after lifetime
```

### Why not `AddOnScreenDebugMessage`?

On UE4SS 4.0 + UE 5.8 the usual debug-message channels are all dead ends:

- `AddOnScreenDebugMessage` — every way of obtaining a `GameEngine` (`FindFirstOf("GameEngine")`, `FindFirstOf("Engine")`, `StaticFindObject("/Script/Engine.Default__GameEngine")`) hands back a `TrivialObject`; the call fails with *attempt to call a TrivialObject value*.
- `KismetSystemLibrary:PrintString` — the call never returns; it wedges the game thread.
- `PlayerController:ClientMessage` — same, hard freeze.

So the mod builds a real UMG widget instead. `UI_ExterminatorEnterWarning_C` is the game's own Exterminator alert, which is why the banner matches the game's art style perfectly.

## Using it with the rename mod

If you also run [DGRenameExterminator](https://github.com/IshAilanses/DumpsterGang-TextRename) (replaces the word "Exterminator" in-game), you will see this:

> The banner pops up as "**灭杀员要打你了！**" and about half a second later **snaps to** your replacement word.

**Why:** this mod's `message_text` contains "灭杀员"; the rename mod scans every TextBlock every 1.5 s and swaps it.

**Fix:** write the replacement word directly into `message_text`:

```lua
message_text = "王警卫要打你了！"   -- match the rename mod's replace_text
```

Save and restart. No more flicker (verified).

---

## Compatibility

- Game version **1.0.0 (7138)** — tested.
- Engine **UE 5.8**, mod loader **UE4SS 4.0.0** (bundled in the `full` package).
- Single-player and host-side multiplayer. Clients need the mod installed locally to see banners triggered by their own hook.

## Files

```
mod/                        mod payload (copy into ue4ss\Mods\)
  enabled.txt
  README.md
  Scripts/
    main.lua                hooks + banner + wind-up
    config.lua              user settings
installer/
  install.bat             double-click launcher (recommended)
  install.ps1             full install (bundles UE4SS)
  install-modonly.ps1       mod-only install
  uninstall.bat           double-click launcher
  uninstall.ps1           removal
  INSTALL.txt               CN quick guide (full)
  INSTALL-modonly.txt       CN quick guide (mod only)
docs/
  warning-preview.png       in-game banner
```

## License

MIT — see [LICENSE](LICENSE).

Not affiliated with the game's developers. Use at your own risk in multiplayer; the mod only reads state and never sends anything over the network.
