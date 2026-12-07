# DGExterminatorWarning

给《Dumpster Gang》的灭杀员（Exterminator）加一层"打人前先警告 + 前摇"。
纯 UE4SS Lua 运行时 mod：**不修改任何游戏原文件**，不打包 pak，卸载时删目录即可。

---

## 它做了什么

灭杀员对你（浣熊）发起攻击 / 把你踢飞的那一刻，你会先看到：

1. **屏幕中央的警告横幅**「灭杀员要打你了！」
   —— 复用的是游戏自己的 `UI_ExterminatorEnterWarning` 控件，字体、描边、出场动画跟原版 UI 完全一致
2. **前摇**：把灭杀员的自身时间流速（`CustomTimeDilation`）瞬间压到 0.05 倍，持续 1.05 秒 —— 动作、走位、攻击判定一起变慢，给你反应时间躲开

提示有 2.5 秒冷却，同一次攻击不会被多个 hook 重复刷屏。

---

## 挂的是哪几个点

攻击不是单个函数，是一条链。为了让"客户端看到动画"和"主机算伤害"两种情况都能触发，一共挂了 4 个 hook（游戏加载后自动重试，直到全部挂上）：

| Hook 目标（`/Game/BP/Characters/BP_Exterminator.BP_Exterminator_C`） | 含义 |
| --- | --- |
| `MC_PlayAttackMontageOnClients` | 攻击动画广播到客户端 —— 你看到抬手的那一刻 |
| `Server_AttemptToAttackRaccoon` | 主机侧发起攻击（`Force` / `Fast` / `AttackType`） |
| `AttemptToAttackRaccoon_Int` | 攻击尝试入口 |
| `ExterminatorDamageTrace_Int` | 伤害判定（真正命中前的 trace） |

任意一个触发就出提示。日志里能看到每条是否挂上：

```
[DGExterminatorWarning] hook OK -> MC_PlayAttackMontageOnClients (id 3)  attack montage multicast to clients
[DGExterminatorWarning] hook OK -> Server_AttemptToAttackRaccoon (id 4)  server-side attack request
[DGExterminatorWarning] hook OK -> AttemptToAttackRaccoon_Int (id 5)  attack attempt entry
[DGExterminatorWarning] hook OK -> ExterminatorDamageTrace_Int (id 6)  damage trace before hit
```

> 早期版本挂的是 `PrepareDoorKick`（踹门），已经换掉了。

---

## 安装

整个目录放到：

```
<游戏>\RaccoonGame\Binaries\Win64\ue4ss\Mods\DGExterminatorWarning\
├─ Scripts\
│  ├─ main.lua
│  └─ config.lua
├─ enabled.txt      ← 空文件，存在即启用
└─ README.md
```

`enabled.txt` 只要存在（哪怕是空的）就会加载，**不用改 `mods.txt`**。如果想显式管理，也可以在 `...\Win64\ue4ss\Mods\mods.txt` 末尾加一行 `DGExterminatorWarning : 1`。

**改完要重开游戏**，UE4SS 只在启动时读一次。

---

## 调参（`Scripts/config.lua`）

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | `true` | 总开关 |
| `windup_seconds` | `1.05` | 前摇时长（秒），0 = 关前摇只留提示。想更明显可以调 1.2~1.5 |
| `windup_speed` | `0.05` | 前摇倍率：灭杀员时间流速压到 5%（越小越慢） |
| `warn_cooldown_seconds` | `2.5` | 连发去重冷却 |
| `message_text` | `灭杀员要打你了！` | 横幅文字 |
| `message_lifetime` | `2.0` | 横幅停留秒数 |
| `freeze_animation` | `true` | 前摇是否用"动画减速"实现 |
| `max_hooks` | `4` | 最多挂几个 hook（1 = 只留 `MC_PlayAttackMontageOnClients`） |
| `hook_retry_ms` / `hook_retry_limit` | `2000` / `30` | 类还没加载时每 2 秒重试一次，最多 30 次 |
| `poll_fallback` | `true` | 兜底轮询灭杀员攻击状态跳变 |
| `poll_interval_ms` | `700` | 兜底轮询间隔 |
| `test_key` | `F9` | 进游戏按一下就会弹一次横幅，用来验证通路 |
| `debug` | `false` | 打开后写更多日志 |

`config.lua` 读不到时脚本会自动用内置默认值，不会因此整个 mod 挂掉。

> `big_text` / `play_sound` / `sound_path` 三个键还留在文件里，**当前版本不起作用**：屏幕文字已改走 UMG 控件，音效通路在这版 UE4SS（4.0 / UE 5.8）上调不通，见下节。

---

## 验证

1. 重开游戏，看 `...\Win64\ue4ss\UE4SS.log`，应该有 4 条 `hook OK`。
2. 进一局游戏，按 **F9** —— 屏幕中央应该弹出带黑描边的白色横幅。这一步只验证提示通路，跟灭杀员无关。
3. 正常玩，被灭杀员追到并攻击时，应该先看到横幅，然后它的攻击动作明显变慢。

日志关键字（`config.debug = true` 时更详细）：

```
test key pressed
message channel: widget
```

---

## 为什么不用 AddOnScreenDebugMessage

这版环境（UE 5.8 + UE4SS 4.0）上三条"往屏幕上写字"的路全断了，都实测过：

| 通路 | 结果 |
| --- | --- |
| `GameEngine:AddOnScreenDebugMessage` | 拿不到可用的 engine 实例（`FindFirstOf("GameEngine")` / `FindFirstOf("Engine")` / `Default__GameEngine` 全是 TrivialObject），调用直接报错 |
| `KismetSystemLibrary:PrintString` | 调用不返回，**游戏线程死锁**，画面冻结 |
| `PlayerController:ClientMessage` | 同上，死锁 |

所以最后用 UMG：`WidgetBlueprintLibrary:Create(pc, UI_ExterminatorEnterWarning_C, pc)` → 写 `AlertTextText` → `AddToViewport`，`message_lifetime` 秒后 `RemoveFromParent`。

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

- 只有"灭杀员"这一类被挂了钩子；狗、其他 AI 没接。
- `Server_AttemptToAttackRaccoon` 是主机侧函数，纯客户端的联机局不会在本机执行 —— 但 `MC_PlayAttackMontageOnClients` 会把动画广播到客户端，所以联机也能看到提示。
- 前摇靠写 `AActor.CustomTimeDilation` 属性（这一版 UE4SS 调不动 `SetCustomTimeDilation` 这个 UFUNCTION，只能用属性赋值，实测有效）。只有在场景里找不到灭杀员时才退回 `SkeletalMeshComponent:SetPlayRate`，那种情况下 Timeline 驱动的攻击减速会弱一些，但提示照常。
- 游戏更新后如果 UFunction 改名，hook 会注册失败，日志里会有 `hook not ready -> xxx`，改 `main.lua` 里的 `HOOK_CANDIDATES` 对应改名字即可。
- 横幅控件路径写的是 `/Game/UI/_MAIN/UI_ExterminatorEnterWarning.UI_ExterminatorEnterWarning_C`，如果游戏大版本更新挪了 UI 资源，改 `main.lua` 里的 `WIDGET_PATH`。
