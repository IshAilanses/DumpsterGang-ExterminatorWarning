# DGExterminatorWarning

给《Dumpster Gang》的灭杀员（Exterminator）加一层"打人前先警告 + 前摇"。
纯 UE4SS Lua 运行时 mod：**不修改任何游戏原文件**，不打包 pak，卸载时删目录即可。

---

## 它做了什么

灭杀员对你（浣熊）发起攻击 / 把你踢飞的那一刻，你会先看到：

1. **屏幕中央红色大字**「灭杀员要打你了！」
2. **一声警报音**（游戏自带的 `sfx_UI_LastPlayerLeftAlert_Cue`）
3. **前摇**：把灭杀员的攻击动画播放速率瞬间压到 0.15 倍，持续 0.85 秒 —— 攻击动作肉眼可见地变慢，给你反应时间躲开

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
[DGExterminatorWarning] hook OK -> MC_PlayAttackMontageOnClients (id 3)
[DGExterminatorWarning] hook OK -> Server_AttemptToAttackRaccoon (id 4)
[DGExterminatorWarning] hook OK -> AttemptToAttackRaccoon_Int (id 5)
[DGExterminatorWarning] hook OK -> ExterminatorDamageTrace_Int (id 6)
```

> 之前那版挂的是 `PrepareDoorKick`（踹门），已经换掉了。

---

## 安装

目录已经在位：

```
D:\App\Steam\steamapps\common\Dumpster Gang\RaccoonGame\Binaries\Win64\ue4ss\Mods\DGExterminatorWarning\
├─ Scripts\
│  ├─ main.lua
│  └─ config.lua
└─ README.md
```

确认 `...\Win64\ue4ss\Mods\mods.txt` 里有这一行（没有就加一行）：

```
DGExterminatorWarning : 1
```

**改完要重开游戏**，UE4SS 只在启动时读一次。

---

## 调参（`Scripts/config.lua`）

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | `true` | 总开关 |
| `windup_seconds` | `0.85` | 前摇时长（秒），0 = 关前摇只留提示 |
| `warn_cooldown_seconds` | `2.5` | 连发去重冷却 |
| `message_text` | `灭杀员要打你了！` | 提示文字 |
| `message_lifetime` | `2.0` | 大字停留秒数 |
| `big_text` | `true` | 屏幕中央大字；`false` 退回左上角 HUD 消息 |
| `play_sound` | `true` | 提示音开关 |
| `sound_path` | `.../sfx_UI_LastPlayerLeftAlert_Cue` | 换音效就改这里 |
| `freeze_animation` | `true` | 前摇是否用"动画减速"实现 |
| `max_hooks` | `4` | 最多挂几个 hook（1 = 只留 `MC_PlayAttackMontageOnClients`） |
| `poll_fallback` | `true` | 兜底轮询灭杀员攻击状态跳变 |
| `test_key` | `F9` | 进游戏按一下就会弹一次提示，用来验证 UI/音效通路 |
| `debug` | `false` | 打开后写更多日志 |

`config.lua` 读不到时脚本会自动用内置默认值，不会因此整个 mod 挂掉。

---

## 验证

1. 重开游戏，看 `...\Win64\ue4ss\UE4SS.log`，应该有 4 条 `hook OK`。
2. 进一局游戏，按 **F9** —— 屏幕中央应该弹红字 + 响警报。这一步只验证提示通路，跟灭杀员无关。
3. 正常玩，被灭杀员追到并攻击时，应该先看到红字 + 警报，然后它的攻击动作明显变慢。

日志关键字（`config.debug = true` 时更详细）：

```
WARNING fired (hook)
```

---

## 已知边界

- 只有"灭杀员"这一类被挂了钩子；狗、其他 AI 没接。
- `Server_AttemptToAttackRaccoon` 是主机侧函数，纯客户端的联机局不会在本机执行 —— 但 `MC_PlayAttackMontageOnClients` 会把动画广播到客户端，所以联机也能看到提示。
- 前摇靠 `SkeletalMeshComponent:SetPlayRate`，如果某个特殊攻击用的是蒙太奇分段或 Timeline（`TL_BossAttack`），减速效果会弱一些，但提示照常。
- 游戏更新后如果 UFunction 改名，hook 会注册失败，日志里会有 `hook not ready -> xxx`，改 `main.lua` 里的 `HOOK_CANDIDATES` 对应改名字即可。
