# Dumpster Gang · 灭杀员预警（DGExterminatorWarning）

给《Dumpster Gang》（小浣熊模拟器）的灭杀员加一层 **"打人前先警告 + 前摇"**。

被灭杀员追到、即将挨打或被踢飞的那一刻，你会先看到屏幕中央的警告横幅，同时它的攻击动作被拖慢到 **0.05 倍速**保持 **1.05 秒** —— 足够你翻个跟头躲开。

纯 **UE4SS Lua 运行时 mod**：不修改游戏任何原文件、不打包 pak、不需要重新编译，删目录即可完全卸载。

```
⚠ 灭杀员要打你了！   ← 游戏原生警告横幅，居中弹出
⏱  灭杀员时间流速 0.05x / 1.05s      ← 前摇，给你反应时间
```

---

## 目录

- [效果](#效果)
- [安装](#安装)
- [调参](#调参)
- [原理](#原理)
- [验证](#验证)
- [卸载](#卸载)
- [已知边界](#已知边界)

---

## 效果

![游戏内效果](docs/warning-preview.png)

| 时机 | 玩家感知 |
| --- | --- |
| 灭杀员开始攻击（抬手 / 广播攻击动画） | 屏幕中央警告横幅 |
| 同一瞬间 | 灭杀员的 `CustomTimeDilation` 降到 `windup_speed`（默认 0.05，即 5%），持续 `windup_seconds` |
| 1.05 秒后 | 速率恢复正常，攻击照常落下 —— 但你已经有时间跑了 |

提示有 `warn_cooldown_seconds`（默认 2.5 秒）去重，一次攻击不会因为挂了多个 hook 而刷屏。

进游戏后按 **F9** 可以手动触发一次提示，用来确认提示通路正常（和灭杀员无关）。

---

## 安装

### 方式 A：一键安装（推荐，含 UE4SS 运行时）

1. 下载 [`DGExterminatorWarning_v1.2.1_full.zip`](https://github.com/IshAilanses/DumpsterGang-ExterminatorWarning/releases/latest)
2. 解压，**双击 `install.bat`**（不要右键 `install.ps1` 运行 —— Windows 默认 Restricted 执行策略会拦住，窗口一闪就关）
3. 安装器会自动在 Steam 库、注册表和常见盘符里找游戏目录，然后：

```
Detected game: D:\...\Dumpster Gang
Copied 16 file(s).
Added DGExterminatorWarning to mods.txt
```

没装过 UE4SS 的机器会被一起装好（`dwmapi.dll` + `ue4ss\`）；已经装过的机器会跳过运行时文件，只放 mod，不会覆盖你现有的配置。

> 脚本被 PowerShell 拦下时：`powershell -ExecutionPolicy Bypass -File install.ps1`（或直接双击 `install.bat`）

### 方式 B：已有 UE4SS，只要 mod

下载 `DGExterminatorWarning_v1.2.1_modonly.zip`，双击 `install-modonly.bat`；
或者手动把 `mod\` 整个目录拷到：

```
<游戏>\RaccoonGame\Binaries\Win64\ue4ss\Mods\DGExterminatorWarning\
```

`mod\enabled.txt` 是空的占位文件，**有它就不需要改 `mods.txt`**。

### 方式 C：手动

1. 装好 [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS)（把 `dwmapi.dll` 和 `ue4ss\` 放到 `...\Binaries\Win64\`）
2. 把 `mod\` 拷成 `...\ue4ss\Mods\DGExterminatorWarning\`
3. 打开 `...\ue4ss\Mods\mods.txt`，加一行 `DGExterminatorWarning : 1`

**改完必须重启游戏** —— UE4SS 只在启动时读一次 mod 列表。

---

## 调参

编辑 `mod\Scripts\config.lua`（或安装后的 `...\Mods\DGExterminatorWarning\Scripts\config.lua`），重启游戏生效：

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | `true` | 总开关 |
| `windup_seconds` | `1.05` | 前摇时长（秒）。设 `0` 只留提示不出前摇 |
| `windup_speed` | `0.05` | 前摇倍率：灭杀员时间流速压到 5%（越小越慢） |
| `warn_cooldown_seconds` | `2.5` | 连发去重冷却 |
| `message_text` | `"灭杀员要打你了！"` | 提示文字，随便改 |
| `big_text` | `true` | `true` 屏幕中央大字；`false` 退回左上角 HUD 消息 |
| `message_lifetime` | `2.0` | 横幅停留秒数 |
| `freeze_animation` | `true` | 前摇是否用「动画减速」实现 |
| `max_hooks` | `4` | 最多挂几个 hook（设 `1` 只留客户端动画广播） |
| `poll_fallback` | `true` | 兜底轮询 `DoorKickAttempts` 跳变（hook 全挂失败时仍有反应） |
| `test_key` | `F9` | 测试键，进游戏按一下弹一次提示 |
| `debug` | `false` | 打开后往 `UE4SS.log` 写更多细节 |

`config.lua` 读不到时脚本会用内置默认值继续跑，不会整个 mod 挂掉。

**想要更硬核的预警**：把 `windup_seconds` 调到 `1.5`、`windup_speed` 调到 `0.02`、`message_lifetime` 调到 `2.5`。
**只想要提示不要影响手感**：把 `freeze_animation` 设 `false`。

---

## 原理

攻击不是单个函数，而是一条链。为了让「主机算伤害」和「客户端看动画」两种情况都能触发，mod 同时挂 4 个 hook（启动后每 2 秒重试，直到全部挂上）：

| Hook 目标（`/Game/BP/Characters/BP_Exterminator.BP_Exterminator_C`） | 含义 |
| --- | --- |
| `MC_PlayAttackMontageOnClients` | 攻击动画广播到客户端 —— 你看到抬手的那一刻 |
| `Server_AttemptToAttackRaccoon` | 主机侧发起攻击（`Force` / `Fast` / `AttackType`） |
| `AttemptToAttackRaccoon_Int` | 攻击尝试入口 |
| `ExterminatorDamageTrace_Int` | 伤害判定（真正命中前的 trace） |

任意一个触发就出提示。前摇通过写 `AActor.CustomTimeDilation` 属性实现（这一版 UE4SS 调不动 `SetCustomTimeDilation` 这个 UFUNCTION，只能属性赋值，实测有效）—— 记下当前值，压到 `0.15`，`ExecuteWithDelay` 到点再恢复；找不到灭杀员时退回 `SkeletalMeshComponent:SetPlayRate`。

提示走 UMG：`WidgetBlueprintLibrary:Create` 造一个游戏自带的 `UI_ExterminatorEnterWarning_C`，把 `AlertTextText` 换成本 mod 的文案，`AddToViewport(150)` 上屏，到点 `RemoveFromParent`。因为用的就是游戏自己的警告控件，字体、描边、出现动画全都原生一致。

mod 构建时用 `FindObjects` 逐级降级拿 `PlayerController`（`FindObjects(n, cls, "", "", 0, false)` → `FindObjects(n, cls)` → `FindFirstOf`），避免不同 UE4SS 版本 API 差异导致整段失效。

---

## 验证

1. 重启游戏，打开 `<游戏>\RaccoonGame\Binaries\Win64\ue4ss\UE4SS.log`，搜索 `DGExterminatorWarning`：

```
loaded. windup=1.05s at 0.05x cooldown=2.5s
hook OK -> MC_PlayAttackMontageOnClients (id 3)   attack montage multicast to clients
hook OK -> Server_AttemptToAttackRaccoon (id 4)   server-side attack request
hook OK -> AttemptToAttackRaccoon_Int (id 5)      attack attempt entry
hook OK -> ExterminatorDamageTrace_Int (id 6)     damage trace before hit
```

2. 进一局，按 **F9** —— 屏幕中央弹出警告横幅 = 通路正常。
3. 正常玩，被灭杀员追到攻击时，应该先看到红字，然后它的动作明显变慢。

没反应时先看日志是 `hook not ready` 还是 `hook FAILED`：前者说明函数还没加载（多等几秒/进对局），后者说明函数名变了（游戏更新）。

---

## 卸载

```powershell
# 只删这个 mod
powershell -ExecutionPolicy Bypass -File uninstall.ps1

# 连 UE4SS 一起删（会让所有 UE4SS mod 失效）
powershell -ExecutionPolicy Bypass -File uninstall.ps1 -RemoveUE4SS
```

手动卸载：删掉 `...\ue4ss\Mods\DGExterminatorWarning\`，再删 `mods.txt` 里那一行。游戏原文件从未被改动。

---

## 和「灭杀员改名」一起用

如果同时装了 [DGRenameExterminator](https://github.com/IshAilanses/DumpsterGang-TextRename)（把游戏里的"灭杀员"替换成别的词），会看到这样一幕：

> 灭杀员抬手 → 横幅弹出「**灭杀员要打你了！**」→ 大约半秒后**突然变成**你设置的替换词。

### 为什么会闪一下

本 mod 的 `message_text` 里写着"灭杀员"，横幅弹出瞬间用的是原文；改名 mod 每 1.5 秒扫一遍屏幕上的 TextBlock，扫到这段文字就替换掉，于是你就看到了"闪变"。

### 怎么消掉

把本 mod 的文案**直接改成替换后的词**，让它一弹出就是对的：

1. 打开 `...\ue4ss\Mods\DGExterminatorWarning\Scripts\config.lua`
2. 改 `message_text`：

```lua
-- 改之前
message_text = "灭杀员要打你了！"
-- 改之后（配合改名 mod 的 replace_text = "王警卫"）
message_text = "王警卫要打你了！"
```

3. 保存，重启游戏。之后横幅不会再闪变（已实测）。

---

## 已知边界

- 只挂了**灭杀员**这一类；狗和其他 AI 没接。
- `Server_AttemptToAttackRaccoon` 是主机侧函数，纯客户端联机局不会在本机执行；但 `MC_PlayAttackMontageOnClients` 会把动画广播过来，所以联机也能看到提示。
- 前摇靠 `CustomTimeDilation`。只有在退回 `SetPlayRate` 的情况下，Timeline 驱动的攻击（如 `TL_BossAttack`）减速才会偏弱，但提示照常。
- 游戏更新后若 UFunction 改名，hook 会失败，按日志把 `mod\Scripts\main.lua` 里 `HOOK_CANDIDATES` 的名字改掉即可。
- 仅支持 Windows / Steam 版；UE4SS 需要与游戏引擎版本（UE 5.8）匹配。

---

## License

MIT。UE4SS 本身遵循其自身许可证（MIT），发布包里的 `ue4ss\LICENSE` 是其原始文件。
